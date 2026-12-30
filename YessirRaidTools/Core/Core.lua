-- Core.lua: saved settings, events and slash commands for Yessir Raid Tools.
local addonName, ns = ...

local DEFAULTS = {
    minLevel = 10, raidIndex = 1, accent = "rust", scale = 1.0,
    logRaids = false, logDungeons = false, logStop = true, logNotify = true,
    acceptFrom = "leader", autoOpenNotes = false, overlayOnReceive = false, noteFontSize = 14,
    sendChannel = "GROUP", sendTarget = "",
    inviteOn = false, inviteWords = "inv, invite", inviteMode = "exact", inviteWho = "guild",
    noteLocked = false, noteAlign = "LEFT", noteOutline = false, noteAlpha = 100, noteBgAlpha = 92, noteScale = 100,
    noteStrata = "BACKGROUND", noteHideSolo = false, noteRaidOnly = false, noteHideCombat = false,
    inviteMax = 40, inviteReply = true, inviteNotify = true,
}

do
    local getMeta = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
    local ok, v = pcall(function() return getMeta and getMeta(addonName, "Version") end)
    ns.version = (ok and v) or "1.9.4"
end

function ns.SetPlan(plan, text)
    ns.plan = plan
    ns.raidIndex = 1
    if ns.db then ns.db.last = text; ns.db.raidIndex = 1; ns.db.renames = {} end
    ns.Print(string.format("Plan loaded: %d-man, %d raid(s), %d players.", plan.size, #plan.raids, plan.total))
    ns.ShowUI("plan")
end

-- Who may send me notes and maps, and what happens when they arrive, is set per sender tier:
-- leader (group leader or assistant in my group), group (anyone else in my group), groupguild (sent on the
-- GUILD channel), anyone (everybody else). Older versions had one "accept from" level plus two global switches.
ns.NOTE_TIERS = { "leader", "group", "groupguild", "anyone" }
function ns.EnsureNoteRules()
    local db = ns.db
    if not db then return end
    local fresh = type(db.noteRules) ~= "table"
    if fresh then db.noteRules = {} end
    local order = { leader = 1, group = 2, groupguild = 3, anyone = 4 }
    local legacy = order[db.acceptFrom or "leader"] or 1
    for i, tier in ipairs(ns.NOTE_TIERS) do
        local r = type(db.noteRules[tier]) == "table" and db.noteRules[tier] or {}
        db.noteRules[tier] = r
        if fresh then
            r.accept = i <= legacy
            r.open = r.accept and db.autoOpenNotes and true or false
            r.pin = r.accept and db.overlayOnReceive and true or false
        end
        if r.accept == nil then r.accept = (tier == "leader") end
        r.open = r.open and true or false
        r.pin = r.pin and true or false
    end
end

-- Which game sound channel every YRT sound plays on (Master ignores the Sound Effects / Music sliders; the others follow them)
ns.SOUND_CHANNELS = {
    { key = "Master", label = "Master" }, { key = "SFX", label = "Sound Effects" }, { key = "Dialog", label = "Dialog" },
    { key = "Ambience", label = "Ambience" }, { key = "Music", label = "Music" },
}
function ns.SoundChannel()
    local c = ns.db and ns.db.soundChannel
    for _, x in ipairs(ns.SOUND_CHANNELS) do if x.key == c then return c end end
    return "Master"
end
function ns.SoundChannelLabel(key)
    for _, x in ipairs(ns.SOUND_CHANNELS) do if x.key == key then return x.label end end
    return "Master"
end
-- plays a file on the chosen channel; if the game rejects that channel it falls back to Master
function ns.SoundsOn() return not (ns.db and ns.db.soundsOn == false) end
-- `force` is for the Test / Play buttons, which play even when sounds are switched off
function ns.PlayFile(path, force)
    if not PlaySoundFile then return false end
    if not force and not ns.SoundsOn() then return false end
    local ok, willPlay = pcall(PlaySoundFile, path, ns.SoundChannel())
    if not ok and ns.SoundChannel() ~= "Master" then ok, willPlay = pcall(PlaySoundFile, path, "Master") end
    return ok and willPlay
end

-- Leadership: guild rank 0 (Guild Master) and rank 1. The whole Leadership section of the window, the leader-only pages and the
-- leadership commands all use this one rule. An unknown rank (guild info not loaded yet) counts as not leadership.
function ns.IsLeadershipRank()
    if not GetGuildInfo then return false end
    local ok, _, _, rankIndex = pcall(GetGuildInfo, "player")
    if not ok then return false end
    if type(issecretvalue) == "function" and issecretvalue(rankIndex) then return false end
    rankIndex = tonumber(rankIndex)
    return rankIndex ~= nil and rankIndex <= 1
end

function ns.NoteRule(tier)
    -- one-time: pinned notes used to default to MEDIUM, which is shared with raid frames and bars, so they sat over some and
    -- under others; the new default keeps them behind the rest of the interface (changeable under Frame strata)
    local db = ns.db
    if db and db.noteStrataV ~= 2 then
        if db.noteStrata == "MEDIUM" then db.noteStrata = "BACKGROUND" end
        db.noteStrataV = 2
    end
    ns.EnsureNoteRules()
    return (ns.db and ns.db.noteRules and ns.db.noteRules[tier]) or { accept = false, open = false, pin = false }
end

-- Renaming a planned player (to match the character name in game). Kept in db.renames, keyed by the name
-- the imported string used, so it survives reloads; a new import starts clean.
local function eachMember(plan, fn)
    for _, raid in ipairs(plan.raids) do
        for _, party in ipairs(raid.parties) do for _, m in ipairs(party) do fn(m) end end
    end
    for _, m in ipairs(plan.bench) do fn(m) end
end

function ns.ApplyRenames(plan)
    local r = ns.db and ns.db.renames
    if not plan or type(r) ~= "table" then return end
    eachMember(plan, function(m)
        local new = r[m.key]
        if new then m.orig, m.name, m.key = m.key, new, string.lower(new) end
    end)
end

function ns.RenamePlayer(key, newName)
    if not ns.plan or not ns.db then return false, "No plan loaded." end
    newName = string.gsub(newName or "", "^%s+", "")
    newName = string.gsub(newName, "%s+$", "")
    if newName == "" then return false, "A name cannot be empty." end
    newName = string.gsub(newName, "%s+", " ")      -- "First Last" names are fine
    if string.find(newName, "[,/;#~=]") then return false, "Names cannot contain , / ; # ~ =" end
    local newKey = string.lower(newName)
    local target, clash
    eachMember(ns.plan, function(m)
        if m.key == key then target = m
        elseif m.key == newKey then clash = m end
    end)
    if not target then return false, "That player is not in the plan." end
    if clash then return false, newName .. " is already in the plan." end
    local orig = target.orig or target.key
    ns.db.renames = type(ns.db.renames) == "table" and ns.db.renames or {}
    eachMember(ns.plan, function(m)
        if m.key == key then m.orig, m.name, m.key = orig, newName, newKey end
    end)
    if newKey == orig then ns.db.renames[orig] = nil else ns.db.renames[orig] = newName end
    return true
end

function ns.SelectRaid(i)
    if not ns.plan then return end
    local n = #ns.plan.raids
    if i < 1 then i = n elseif i > n then i = 1 end
    ns.raidIndex = i
    if ns.db then ns.db.raidIndex = i end
    ns.RefreshUI()
end

local handlers = {}

function handlers.ADDON_LOADED(name)
    if name ~= addonName then return end
    YessirRaidToolsDB = YessirRaidToolsDB or {}
    local db = YessirRaidToolsDB
    ns.db = db
    for k, v in pairs(DEFAULTS) do
        if db[k] == nil then db[k] = v end
    end
    -- v1.1 look: the old default accent (teal) becomes the new default (brass); other choices are kept
    if not db.designV then
        if db.accent == "teal" or db.accent == "amber" then db.accent = "rust" end
        db.designV = 1
    end
    ns.EnsureNoteRules()
    if ns.Fonts then ns.Fonts.Apply(true) end   -- the saved font, before any window is built
    if db.visLocked == nil then db.visLocked = db.noteLocked and true or false end   -- the visual note has its own lock
    db.sideload = type(db.sideload) == "table" and db.sideload or {}
    if db.sideloadDefaultsV ~= 1 then               -- one-time: forget the old off choice so on-by-default takes effect
        db.sideload.johncena = nil
        db.sideloadDefaultsV = 1
    end
    db.managedAddons = type(db.managedAddons) == "table" and db.managedAddons or {}
    db.notes = type(db.notes) == "table" and db.notes or {}
    db.visuals = type(db.visuals) == "table" and db.visuals or {}
    ns.RegisterPrefix()
    if ns.Sideload then ns.Sideload.ApplyAll() end
    if db.last then
        local plan = ns.ParsePlan(db.last)
        if plan then
            ns.plan = plan
            ns.ApplyRenames(plan)
            ns.raidIndex = math.max(1, math.min(db.raidIndex or 1, #plan.raids))
        end
    end
end

local function overlayRules() if ns.UpdateOverlayVisibility then ns.UpdateOverlayVisibility() end end

-- Instance info is not always settled the moment a loading screen ends, so the combat log rules are checked again a
-- little later (they only act when the log is in the wrong state, so the extra checks do nothing when it is right).
local function logChecks()
    ns.UpdateCombatLog()
    if C_Timer and C_Timer.After then
        C_Timer.After(2, function() ns.UpdateCombatLog() end)
        C_Timer.After(7, function() ns.UpdateCombatLog() end)
    end
end

function handlers.PLAYER_ENTERING_WORLD()
    logChecks()
    overlayRules()
end

function handlers.ZONE_CHANGED_NEW_AREA()
    logChecks()
    overlayRules()
end

-- A raid forming fires this event many times in a row; redraw once after it settles.
local rosterPending = false
function handlers.GROUP_ROSTER_UPDATE()
    if ns.Versions and ns.Versions.HelloGroup then ns.Versions.HelloGroup() end
    if rosterPending then return end
    local function go()
        rosterPending = false
        ns.RefreshUI()
        overlayRules()
    end
    if C_Timer and C_Timer.After then
        rosterPending = true
        C_Timer.After(0.25, go)
    else
        go()
    end
end

function handlers.READY_CHECK()
    if ns.Buffs then ns.Buffs.OnReadyCheck() end
end

function handlers.READY_CHECK_CONFIRM(unit)
    if ns.Buffs then ns.Buffs.OnReadyCheckConfirm(unit) end
end

function handlers.READY_CHECK_FINISHED()
    if ns.Buffs then ns.Buffs.OnReadyCheckFinished() end
end

function handlers.PLAYER_LOGIN()
    if ns.Versions then ns.Versions.HelloLogin() end
    if ns.Profiles then ns.Profiles.OnLogin() end
    if ns.Fonts and C_Timer and C_Timer.After then C_Timer.After(4, ns.Fonts.Scan) end   -- other addons have registered their fonts by now
end

function handlers.PLAYER_LOGOUT()
    if ns.Profiles then ns.Profiles.OnLogout() end
end

function handlers.PLAYER_REGEN_DISABLED()
    if ns.SetCombatState then ns.SetCombatState(true) end
end

function handlers.PLAYER_REGEN_ENABLED()
    if ns.SetCombatState then ns.SetCombatState(false) end
end

function handlers.CHAT_MSG_ADDON(prefix, text, channel, sender)
    ns.HandleAddonMessage(prefix, text, channel, sender)
end

function handlers.CHAT_MSG_WHISPER(msg, sender, _, _, _, _, _, _, _, _, _, guid)
    if ns.db and ns.db.inviteOn then ns.HandleWhisper(msg, sender, guid) end
end

function handlers.CHAT_MSG_SYSTEM(text)
    if ns.OnSystemMessage then ns.OnSystemMessage(text) end
end

function handlers.GUILD_ROSTER_UPDATE()
    if ns.db and ns.db.inviteOn and ns.db.inviteWho == "guild" then ns.UpdateGuildNames() end
end

local events = CreateFrame("Frame")
events:SetScript("OnEvent", function(_, event, ...)
    local h = handlers[event]
    if h then h(...) end
end)
for event in pairs(handlers) do events:RegisterEvent(event) end

function YessirRaidTools_OnCompartmentClick()
    ns.ToggleUI()
end

local function benchList()
    if not ns.plan then ns.Print("No plan loaded.") return end
    if #ns.plan.bench == 0 then ns.Print("Nobody is listed as available-but-not-placed.") return end
    local names = {}
    for i, m in ipairs(ns.plan.bench) do names[i] = m.name .. " (" .. m.spec .. ")" end
    ns.Print("Not placed: " .. table.concat(names, ", "))
end

-- /yclc: the Yessir Corrupt Loot Council. Same commands as /yrt loot.
function ns.YCLCCommand(rest)
    rest = rest or ""
    local a = string.lower(string.match(rest, "^(%S*)") or "")
    if a == "" then
        if ns.IsLeadershipRank and ns.IsLeadershipRank() then ns.ShowUI("lootmaster") else ns.LMUI.ShowResponse() end
    elseif a == "respond" or a == "answer" then ns.LMUI.ShowResponse()
    elseif a == "council" and (string.match(rest, "^%S*%s*(.*)$") or "") == "" then ns.LMUI.ShowLeader()
    else ns.LM.Slash(rest) end
end
SLASH_YCLC1 = "/yclc"
SlashCmdList["YCLC"] = function(msg) ns.YCLCCommand(msg) end

SLASH_YESSIRRAIDTOOLS1 = "/yrt"
SLASH_YESSIRRAIDTOOLS2 = "/yessir"
SlashCmdList["YESSIRRAIDTOOLS"] = function(msg)
    msg = msg or ""
    local cmd, rest = string.match(msg, "^%s*(%S*)%s*(.-)%s*$")
    cmd = string.lower(cmd or "")
    local n = tonumber(rest)
    if cmd == "" or cmd == "show" or cmd == "toggle" then
        ns.ToggleUI()
    elseif cmd == "import" then
        if rest ~= "" then
            local plan, err = ns.ParsePlan(rest)
            if plan then ns.SetPlan(plan, rest) else ns.Print("Import failed: " .. tostring(err)) end
        else
            ns.ShowUI("import")
        end
    elseif cmd == "export" then
        ns.ShowUI("export")
    elseif cmd == "settings" or cmd == "options" or cmd == "config" then
        ns.ShowUI("settings")
    elseif cmd == "log" then
        local arg = string.lower(rest)
        if arg == "on" then ns.ToggleLogging(true)
        elseif arg == "off" then ns.ToggleLogging(false)
        elseif arg == "status" then ns.LogStatus()
        elseif arg == "debug" then ns.SetLogDebug(not (ns.db and ns.db.logDebug))
        else ns.ToggleLogging() end
    elseif cmd == "raid" and n then
        ns.SelectRaid(n)
    elseif cmd == "apply" then
        ns.ApplyGroups(n or ns.raidIndex)
    elseif cmd == "addons" or cmd == "addon" then
        ns.ShowUI("addons")
    elseif cmd == "notes" or cmd == "note" then
        ns.ShowUI("notes")
    elseif cmd == "version" or cmd == "versions" then
        local arg = string.lower(rest)
        if arg == "notify" then
            ns.db.versionNotice = (ns.db.versionNotice == false)
            ns.Print("Out-of-date notices are " .. (ns.db.versionNotice and "on." or "off."))
        elseif arg == "check" then ns.ShowUI("versions") ns.Versions.Request()
        elseif arg == "popup" then ns.Versions.ShowUpdatePopup(ns.version, "9.9.9", "a test")
        elseif arg == "guild" then ns.ShowUI("versions") ns.Versions.RequestGuild()
        elseif arg == "report" then ns.Versions.Report()
        else ns.ShowUI("versions") end
    elseif cmd == "pull" then
        local arg = string.lower(rest)
        if arg == "voices" then ns.Timers.PrintVoices()
        elseif arg == "debug" then ns.Timers.ToggleDebug()
        elseif arg == "cancel" then ns.Timers.Cancel(true) else ns.Timers.StartPull(tonumber(arg)) end
    elseif cmd == "break" then
        local arg = string.lower(rest)
        if arg == "cancel" then ns.Timers.Cancel(true) else ns.Timers.StartBreak(tonumber(arg)) end
    elseif cmd == "loot" and (rest == "" or string.lower(rest) == "post") then
        if string.lower(rest) == "post" then ns.Loot.PostBoss() else ns.ShowUI("loot") end
    elseif cmd == "fights" or cmd == "enc" then
        if string.lower(rest) == "report" then ns.Encounters.Report() else ns.ShowUI("fights") end
    elseif cmd == "groups" then
        local gl = string.lower(rest or "")
        if gl == "debug" then ns.GroupsDebug() elseif string.sub(gl, 1, 5) == "move " then ns.GroupsMoveTest(string.sub(rest, 6)) else ns.ShowUI("groups") end
    elseif cmd == "specs" then
        local a = string.lower(string.match(rest, "^(%S*)") or "")
        if a == "ask" then ns.Specs.AskGuild()
        elseif a == "inspect" then ns.Specs.InspectGroup()
        elseif a == "debug" then ns.Specs.Debug()
        elseif a == "reset" then ns.Specs.Reset() ns.Print("Cleared the saved spec list.")
        elseif a == "mine" or a == "my" then
            local arg = string.match(rest, "^%S*%s*(.*)$") or ""
            if string.lower(arg) == "clear" then ns.Specs.SetMine(nil, nil) ns.Print("Your spec was cleared.")
            elseif arg == "" then
                local m, sc = ns.Specs.GetMine()
                ns.Print("Your spec: " .. (m and (m .. (sc and (" / " .. sc) or "")) or "not set") .. ".  Set it with: /yrt specs mine <main> [/ <secondary>]  (or on the Guild specs page)")
            else
                local m, sc = string.match(arg, "^(.-)%s*/%s*(.-)$")
                if not m then m = arg end
                local list = ns.Specs.SpecChoices(ns.Specs.MyClass())
                local function match(x)
                    if not x or x == "" then return nil end
                    for _, n in ipairs(list) do if string.lower(n) == string.lower(x) then return n end end
                    for _, n in ipairs(list) do if string.find(string.lower(n), string.lower(x), 1, true) then return n end end
                    return nil
                end
                local mm, ss = match(m), match(sc)
                if not mm then ns.Print("Unknown spec. Your class offers: " .. table.concat(list, ", ")) else
                    ns.Specs.SetMine(mm, ss) ns.Print("Your spec: " .. mm .. (ss and (" / " .. ss) or "") .. ". It is shared with your guild out of combat.")
                end
            end
        else ns.ShowUI("specs") end
    elseif cmd == "loot" or cmd == "lootmaster" or cmd == "lm" then
        ns.YCLCCommand(rest)
    elseif cmd == "attune" or cmd == "attunes" or cmd == "attunements" then
        local a = string.lower(string.match(rest, "^(%S*)") or "")
        if a == "ask" then ns.Attunes.AskGuild()
        elseif a == "me" or a == "my" then ns.Attunes.PrintMine()
        elseif a == "remind" then
            local args = string.match(rest, "^%S*%s*(.*)$") or ""
            local first, after = string.match(args, "^(%S*)%s*(.*)$")
            local key, note = "ony", args
            if ns.Attunes.Def(string.lower(first or "")) then key, note = string.lower(first), after end
            local ok, n = ns.Attunes.Remind(key, note)
            if ok then ns.Print("Reminder sent. " .. (n or 0) .. " reporting member(s) are not attuned.") end
        elseif a == "remindme" then
            local args = string.match(rest, "^%S*%s*(.*)$") or ""
            local first, after = string.match(args, "^(%S*)%s*(.*)$")
            local key, note = nil, args
            if ns.Attunes.Def(string.lower(first or "")) then key, note = string.lower(first), after end
            ns.Attunes.RemindMe(key, note)
        elseif a == "test" then ns.Attunes.TestReminder()
        elseif a == "reset" then ns.Attunes.Reset() ns.Print("Cleared the saved attunement list.")
        else ns.ShowUI("attune") end
    elseif cmd == "soundchannel" or cmd == "sound" then
        local want = string.lower(string.match(rest, "^(%S*)") or "")
        local hit
        for _, x in ipairs(ns.SOUND_CHANNELS) do if string.lower(x.key) == want or string.lower(x.label) == want then hit = x.key end end
        if hit then
            ns.db.soundChannel = hit
            ns.Print("Sound channel: " .. ns.SoundChannelLabel(hit) .. ".")
        else
            ns.Print("Sound channel is " .. ns.SoundChannelLabel(ns.SoundChannel()) .. ". Choose with /yrt soundchannel master|sfx|dialog|ambience|music (or Meme > Guild deaths).")
        end
    elseif cmd == "lmuse" then
        if ns.LM and ns.LM.DebugUse then ns.LM.DebugUse(rest) end
    elseif cmd == "dongbonus" then
        local M = ns.Meme
        local a, b = string.match(rest, "^(%S*)%s*(.*)$")
        a = string.lower(a or "")
        if a == "" or a == "list" then M.BonusList()
        elseif a == "sync" then M.AskBonuses() ns.Print("Asked the guild for the bonus list.")
        else
            local which, pct = string.match(string.lower(b or ""), "^(%a+)%s+(%-?%d+%.?%d*)$")
            if which == "remove" or (b or "") == "remove" then M.SetBonus(a, "both", 0)
            elseif (which == "length" or which == "girth" or which == "both") and pct then M.SetBonus(a, which, pct)
            else ns.Print("Usage: /yrt dongbonus <name> length|girth|both <percent>   (negative shrinks, 0 or 'remove' clears it)   |   /yrt dongbonus list") end
        end
    elseif cmd == "logs" then
        local a, b = string.match(rest, "^(%S*)%s*(.*)$")
        ns.ShowLogs(a, string.lower(b or ""))
    elseif cmd == "67" then
        ns.Meme.Flash67(true)   -- test: plays the popup locally, nothing is sent to anyone
    elseif cmd == "virgin" or cmd == "meme" then
        local arg = string.lower(rest)
        if arg == "post" then ns.Meme.Roll(true) elseif arg == "roll" then ns.Meme.Roll(false) elseif arg == "list" then ns.Meme.List() else ns.ShowUI("meme") end
    elseif cmd == "deaths" or cmd == "death" then
        local arg = string.lower(rest)
        if arg == "post" then ns.Deaths.PostBoard() elseif arg == "list" then ns.Deaths.Print() elseif arg == "test" then ns.Deaths.Test() elseif arg == "debug" then ns.Deaths.ToggleDebug() elseif arg == "stat" then ns.Deaths.PrintStat() elseif arg == "name" or arg == "names" then ns.Deaths.PrintNames() elseif string.sub(arg, 1, 3) == "log" then ns.Deaths.ShowLog((string.gsub(string.sub(arg, 4), "^%s+", ""))) elseif string.sub(arg, 1, 7) == "remove " then ns.Deaths.Remove(string.sub(rest, 8)) else ns.ShowUI("meme") end
    elseif cmd == "buffs" or cmd == "buff" then
        local arg = string.lower(rest)
        if arg == "report" then ns.Buffs.Report() elseif arg == "test" then ns.Buffs.Show(true) else ns.ShowUI("buffs") end
    elseif cmd == "brez" or cmd == "rebirth" then
        ns.ShowUI("brez")
    elseif cmd == "innervate" or cmd == "inn" then
        ns.ShowUI("innervate")
    elseif cmd == "profile" or cmd == "profiles" then
        ns.ShowUI("profiles")
    elseif cmd == "gear" or cmd == "enchants" then
        local arg = string.lower(rest)
        if arg == "scan" then ns.ShowUI("gear") ns.Gear.Scan(false)
        elseif arg == "report" then ns.Gear.Report()
        else ns.ShowUI("gear") end
    elseif cmd == "visual" or cmd == "map" or cmd == "maps" then
        ns.ShowUI("visual")
    elseif cmd == "whisper" or cmd == "invites" then
        local arg = string.lower(rest)
        if arg == "on" or arg == "off" then
            ns.db.inviteOn = (arg == "on")
            ns.Print("Whisper invites " .. (arg == "on" and "on." or "off."))
            if ns.RefreshInvites then ns.RefreshInvites() end
        else
            ns.ShowUI("invites")
        end
    elseif cmd == "invite" then
        ns.InviteMissing(n or ns.raidIndex)
    elseif cmd == "moves" then
        ns.PrintMoves(n or ns.raidIndex)
    elseif cmd == "bench" then
        benchList()
    else
        ns.Print("Commands: /yrt (open window) | settings | import | export | log [on|off|status|debug] | raid <n> | apply | invite | moves | bench | groups")
        ns.Print("Raid day: /pull [seconds|cancel] | /break [minutes|cancel] | brez | innervate | buffs [test|report] | gear [scan|report] | loot [post] | fights [report] | version [check|guild|report]")
        ns.Print("Other: notes | visual | whisper [on|off] | addons | profiles | virgin [roll|post|list] | deaths [list|post|test|debug|log|stat|name|remove] | logs [name]")
    end
end
