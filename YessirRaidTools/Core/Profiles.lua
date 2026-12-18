-- Profiles.lua: named sets of settings that can be saved, and a profile chosen for each character.
-- A profile holds look and behaviour settings (window, pinned notes, invites, combat log, sharing rules, gear
-- slots, John Cena options). It does not hold the plan, your notes and maps, or other saved data.
-- The profile chosen for a character is loaded when that character logs in, and is saved back when the
-- character logs out or when Save is pressed.
local addonName, ns = ...

local P = {}
ns.Profiles = P

local KEYS = {
    "minLevel", "accent", "scale",
    "logRaids", "logDungeons", "logStop", "logNotify",
    "acceptFrom", "autoOpenNotes", "overlayOnReceive", "noteRules",
    "sendChannel",
    "inviteOn", "inviteWords", "inviteMode", "inviteWho", "inviteMax", "inviteReply", "inviteNotify",
    "noteFontSize", "noteLocked", "visLocked", "noteAlign", "noteOutline", "noteAlpha", "noteBgAlpha", "noteScale",
    "noteStrata", "noteHideSolo", "noteRaidOnly", "noteHideCombat", "noteW", "noteH", "visW", "overlay", "overlayV",
    "gearCheck", "gearOnlyMissing", "buffsOn", "buffsAlways", "buffCats", "buffCustom", "versionChannel", "lootMin", "lootChat", "lootChatLeader", "lootChannel", "pullDefault", "breakDefault", "timerSync", "timerChat", "timerBossMods", "inviteRequests", "promoteOn", "promoteNames", "promoteRanks", "timerVoice", "timerVoiceSet", "brezShow", "brezRaidOnly", "brezLock", "brezNames", "brezCall", "innShow", "innRaidOnly", "innLock", "innNames", "breakPicture", "uiFont", "uiFontPath", "uiFontTitles", "versionNotice", "memeDong", "meme67", "memeVirgChat", "specShare", "memeChannel", "memeSelf", "deathOn", "deathSound", "deathPost", "deathStyle", "deathChat", "deathSoundFile", "soundChannel", "soundsOn", "visualPopup", "deathWipeSilence", "meme67Sound", "deathCustom",
    "cena", "sideload",
}
P.KEYS = KEYS

local function copy(v)
    if type(v) ~= "table" then return v end
    local out = {}
    for k, x in pairs(v) do out[k] = copy(x) end
    return out
end

local function db() return ns.db end

function P.CharName()
    local n = UnitName and UnitName("player")
    if type(issecretvalue) == "function" and issecretvalue(n) then n = nil end
    return n or "Unknown"
end

function P.CharKey()
    local realm = (GetNormalizedRealmName and GetNormalizedRealmName()) or (GetRealmName and GetRealmName()) or ""
    if type(realm) ~= "string" then realm = "" end
    return P.CharName() .. "-" .. realm
end

local function store()
    local d = db()
    if not d then return nil end
    d.profiles = type(d.profiles) == "table" and d.profiles or {}
    d.charProfile = type(d.charProfile) == "table" and d.charProfile or {}
    return d
end

function P.List()
    local d = store()
    local out = {}
    if d then for name in pairs(d.profiles) do out[#out + 1] = name end end
    table.sort(out, function(a, b) return string.lower(a) < string.lower(b) end)
    return out
end

function P.Exists(name) local d = store() return d ~= nil and d.profiles[name] ~= nil end

function P.Active()
    local d = store()
    if not d then return nil end
    local name = d.charProfile[P.CharKey()]
    if name and d.profiles[name] then return name end
    return nil
end

local function snapshot()
    local d = db()
    local data = {}
    for _, k in ipairs(KEYS) do
        if d[k] ~= nil then data[k] = copy(d[k]) end
    end
    return data
end

-- Make the running addon match the settings that were just loaded.
function P.Reapply()
    if ns.EnsureNoteRules then ns.EnsureNoteRules() end
    if ns.Sideload then ns.Sideload.ApplyAll() end
    if ns.W and ns.W.RefreshAccent then ns.W.RefreshAccent() end
    if ns.ApplyWindowScale then ns.ApplyWindowScale() end
    if ns.RefreshOverlay then ns.RefreshOverlay() end
    if ns.UpdateOverlayVisibility then ns.UpdateOverlayVisibility() end
    if ns.UpdateCombatLog then ns.UpdateCombatLog() end
    if ns.RefreshInvites then ns.RefreshInvites() end
    if ns.RefreshUI then ns.RefreshUI() end
end

local function valid(name)
    name = tostring(name or "")
    name = string.gsub(name, "^%s+", "")
    name = string.gsub(name, "%s+$", "")
    if name == "" then return nil, "Type a name for the profile." end
    if #name > 30 then return nil, "Profile names are at most 30 characters." end
    return name
end

-- Save the current settings as a new profile and use it for this character.
function P.Create(name)
    local d = store()
    if not d then return false, "Not loaded yet." end
    local clean, err = valid(name)
    if not clean then return false, err end
    if d.profiles[clean] then return false, "A profile called " .. clean .. " already exists." end
    d.profiles[clean] = { saved = (time and time()) or 0, data = snapshot() }
    d.charProfile[P.CharKey()] = clean
    return true, clean
end

-- Write the current settings into a profile (the active one by default).
function P.Save(name)
    local d = store()
    if not d then return false end
    name = name or P.Active()
    if not name or not d.profiles[name] then return false, "No profile is selected for this character." end
    d.profiles[name] = { saved = (time and time()) or 0, data = snapshot() }
    return true, name
end

-- Load a profile's settings now and use it for this character. name = nil: stop using a profile.
function P.Use(name)
    local d = store()
    if not d then return false end
    if name == nil then
        d.charProfile[P.CharKey()] = nil
        return true
    end
    local p = d.profiles[name]
    if not p then return false, "That profile does not exist." end
    for _, k in ipairs(KEYS) do
        if p.data[k] ~= nil then d[k] = copy(p.data[k]) end
    end
    d.charProfile[P.CharKey()] = name
    P.Reapply()
    return true
end

function P.Delete(name)
    local d = store()
    if not d or not d.profiles[name] then return false end
    d.profiles[name] = nil
    for ck, pn in pairs(d.charProfile) do
        if pn == name then d.charProfile[ck] = nil end
    end
    return true
end

-- Characters that have a profile chosen: { { char = "Name-Realm", profile = "X" }, ... }
function P.Assignments()
    local d = store()
    local out = {}
    if d then
        for ck, pn in pairs(d.charProfile) do
            if d.profiles[pn] then out[#out + 1] = { char = ck, profile = pn } end
        end
    end
    table.sort(out, function(a, b) return string.lower(a.char) < string.lower(b.char) end)
    return out
end

-- Login: load this character's profile. Logout: save into it.
function P.OnLogin()
    local name = P.Active()
    if name then P.Use(name) end
end

function P.OnLogout()
    if P.Active() then P.Save() end
end
