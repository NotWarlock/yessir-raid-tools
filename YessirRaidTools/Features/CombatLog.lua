-- CombatLog.lua: optionally turns the combat log on when you enter a raid (and off again when you
-- leave), using the settings stored in ns.db, and lets you switch it by hand.
--
-- What we learned from the real client: LoggingCombat() reports OFF even while logging is on, and the
-- /combatlog command run from an addon always answers "Combat being logged" (it sees OFF every time).
-- So the state is never read from LoggingCombat(). Instead:
--   * We call LoggingCombat(true) or LoggingCombat(false) explicitly. That sets a state, it does not
--     toggle, so repeating it or clicking fast can never leave the log the wrong way round.
--   * The game's own chat lines ("Combat being logged to ..." / "Combat no longer being logged") are the
--     truth. ns.OnSystemMessage reads them and remembers the real state.
--   * After a request we wait for the matching line and tell you in chat if it never comes.
-- Rules that keep it predictable:
--   * A log you started yourself is never switched off by the addon.
--   * If you flip the log by hand (Toggle now, /yrt log) while inside an instance, the automatic
--     rules leave it alone until you leave that instance. Changing a setting clears that override.
local addonName, ns = ...

local known                         -- true / false once the game has told us, nil before that
local wanted, message, gen = nil, nil, 0
local WAIT = 1.2

local function now() return (GetTime and GetTime()) or 0 end

local function rawLogging()
    if type(LoggingCombat) ~= "function" then return nil end
    local ok, value = pcall(LoggingCombat)
    if not ok then return nil end
    return value and true or false
end

local function refresh()
    if ns.RefreshSettings then ns.RefreshSettings() end
end

local function debug(text)
    if ns.db and ns.db.logDebug then ns.Print("|cff8c919c[log]|r " .. text) end
end

-- What we believe right now: the pending wish, else what the game last told us, else a getter that said ON.
local function readLogging()
    if wanted ~= nil then return wanted end
    if known ~= nil then return known end
    return rawLogging() == true
end

-- confirmed = the game said so; otherwise we assume the request worked and say it was not confirmed.
local function finish(ok, confirmed)
    local m = message
    wanted, message = nil, nil
    if ok then
        if m then
            if confirmed == false then m = m .. " |cff8c919c(the game gave no confirmation; if no log file is written, type /combatlog)|r" end
            ns.Print(m)
        end
    else
        ns.Print("Could not change the combat log (LoggingCombat is not available). Type /combatlog instead.")
    end
    refresh()
end

-- Called with the text of every system message; picks out the game's combat log lines.
function ns.OnSystemMessage(text)
    if type(issecretvalue) == "function" and issecretvalue(text) then return end
    if type(text) ~= "string" then return end
    if not string.find(text, "ogged", 1, true) then return end      -- every chat line passes through here: bail out fast
    local lower = string.lower(text)
    local state
    if string.find(lower, "no longer being logged", 1, true) then state = false
    elseif string.find(lower, "being logged to", 1, true) then state = true
    elseif COMBATLOGDISABLED and text == COMBATLOGDISABLED then state = false end
    if state == nil then return end
    known = state
    debug("game says logging is " .. (state and "ON" or "OFF"))
    if wanted ~= nil and wanted == state then finish(true, true) else refresh() end
end

-- Ask for a state. text is printed once the game confirms it.
local function setLogging(on, text)
    on = on and true or false
    gen = gen + 1
    local mine = gen
    wanted, message = on, text
    refresh()
    if type(LoggingCombat) ~= "function" then finish(false) return false end
    local ok, err = pcall(LoggingCombat, on)
    debug("LoggingCombat(" .. tostring(on) .. ") " .. (ok and "called" or ("failed: " .. tostring(err))))
    if not ok then finish(false) return false end
    if C_Timer and C_Timer.After then
        C_Timer.After(WAIT, function()
            if gen ~= mine or wanted ~= on then return end          -- answered already, or superseded
            local confirmed = (known == on) or (on and rawLogging() == true)
            known = on                                              -- no contradicting evidence: trust the request
            finish(true, confirmed and true or false)
        end)
    else
        known = on
        finish(true, false)
    end
    return true
end

-- The game's lines reach us as system events and also straight through the chat frame; listen to both.
if hooksecurefunc and DEFAULT_CHAT_FRAME then
    pcall(hooksecurefunc, DEFAULT_CHAT_FRAME, "AddMessage", function(_, text) ns.OnSystemMessage(text) end)
end

local function instanceKey()
    local inInstance = IsInInstance()
    if not inInstance then return nil end
    local name, _, _, _, _, _, _, instanceID = GetInstanceInfo()
    return tostring(instanceID or name or "?")
end

function ns.IsLogging()
    return readLogging()
end

-- Should logging be on for where the player is right now? Returns wanted, instanceName, instanceType.
function ns.WantLogging()
    local db = ns.db
    if not db then return false end
    local inInstance, instanceType = IsInInstance()
    local name, infoType = nil, nil
    if GetInstanceInfo then name, infoType = GetInstanceInfo() end
    -- IsInInstance can lag behind GetInstanceInfo right after a loading screen: trust either one
    if not inInstance and (infoType == "raid" or infoType == "party") then inInstance, instanceType = true, infoType end
    if inInstance and (instanceType == nil or instanceType == "none") and infoType then instanceType = infoType end
    if not inInstance then return false, name, instanceType end
    if instanceType == "raid" and db.logRaids then return true, name, instanceType end
    if instanceType == "party" and db.logDungeons then return true, name, instanceType end
    return false, name, instanceType
end

-- Called on zone changes and whenever a setting changes.
function ns.UpdateCombatLog()
    local db = ns.db
    if not db then return end
    local want, name = ns.WantLogging()
    local key = instanceKey()
    if db.manualKey and db.manualKey ~= key then db.manualKey = nil end   -- left the instance we overrode in
    local where = name and name ~= "" and (" in " .. name) or ""
    if want then
        if db.manualKey ~= nil and db.manualKey == key then
            refresh()
            return                                    -- flipped by hand in this instance: leave it
        end
        if known ~= true and wanted ~= true then
            db.startedByUs = true
            setLogging(true, db.logNotify and ("Combat log |cff40d973ON|r" .. where .. ".") or nil)
        end
    elseif db.startedByUs then
        db.startedByUs = false
        if db.logStop and readLogging() then
            setLogging(false, db.logNotify and "Combat log |cfff25252OFF|r." or nil)
        end
    end
    refresh()
end

-- Manual switch: ns.ToggleLogging() flips it, ns.ToggleLogging(true/false) forces it.
function ns.ToggleLogging(force)
    local target
    if force == nil then target = not readLogging() else target = force and true or false end
    if ns.db then
        ns.db.startedByUs = false                      -- a manual choice is never undone automatically
        ns.db.manualKey = instanceKey()                -- and the automatic rules stay out of this instance
    end
    setLogging(target, "Combat log " .. (target and "|cff40d973ON|r" or "|cfff25252OFF|r") .. ".")
end

-- A setting changed: forget any manual override and apply the rules right away.
function ns.ApplyLogSettings()
    if ns.db then ns.db.manualKey = nil end
    ns.UpdateCombatLog()
end

function ns.SetLogDebug(on)
    if ns.db then ns.db.logDebug = on and true or false end
    ns.Print("Combat log debug messages " .. (on and "on." or "off."))
end

function ns.LogStatus()
    local db = ns.db or {}
    local raw = rawLogging()
    local auto, name, itype = ns.WantLogging()
    ns.Print(string.format("Combat log: game last said %s; getter says %s (it is not trusted); pending=%s. Instance: %s (%s). Auto wants it %s. startedByUs=%s, manual override=%s.",
        known == nil and "nothing yet" or (known and "ON" or "OFF"), raw == nil and "n/a" or (raw and "ON" or "OFF"), tostring(wanted),
        tostring(name or "-"), tostring(itype or "-"), auto and "ON" or "OFF",
        tostring(db.startedByUs and true or false), tostring(db.manualKey or "none")))
end
