-- Roster.lua: everything that touches the game API (group roster, invites, group moves, exports).
-- Forever uses the modern Mainline API with "secret values", so every value that comes from
-- the game is checked with issecretvalue before it is compared or printed.
local addonName, ns = ...

local PREFIX = "|cff12d6b0[YRT]|r "
function ns.Print(msg) print(PREFIX .. tostring(msg)) end

-- ---------------------------------------------------------------- separate debug logs
-- One saved ring buffer per feature, so a problem in one place is not buried under the lines of another.
-- /yrt logs lists them, /yrt logs <name> [lines|clear] shows or clears one. The death log keeps its old name too
-- (/yrt deaths log). The last 300 lines of each are kept in the saved data.
ns.LOGS = {
    { key = "deaths",   label = "Guild deaths (claims, posts, totals)",            db = "deathLog" },
    { key = "dong",     label = "Dong meters, dong board, averages, 67",           db = "logDong" },
    { key = "virgin",   label = "Virgin tracker, !virg, /played sharing",          db = "logVirgin" },
    { key = "versions", label = "Version checks and out-of-date notices",          db = "logVersions" },
    { key = "specs",    label = "Guild specs (asking, inspecting, results)",       db = "logSpecs" },
}
local LOG_KEEP = 300
local function logDef(key)
    for _, l in ipairs(ns.LOGS) do if l.key == key then return l end end
end

function ns.LogTo(cat, msg)
    local def = logDef(cat)
    if not def or not ns.db then return end
    local lg = ns.db[def.db]
    if not lg then lg = {} ns.db[def.db] = lg end
    local stamp = (date and time) and date("%H:%M:%S", time()) or "?"
    local lock = (C_ChatInfo and C_ChatInfo.InChatMessagingLockdown and C_ChatInfo.InChatMessagingLockdown() == true) and " [LOCKED]" or ""
    lg[#lg + 1] = stamp .. lock .. " " .. tostring(msg)
    if #lg > LOG_KEEP then table.remove(lg, 1) end
end

function ns.ShowLogs(cat, arg)
    cat = string.lower(cat or "")
    if cat == "" then
        ns.Print("Debug logs (use /yrt logs <name> [lines|clear]):")
        for _, l in ipairs(ns.LOGS) do
            local lg = ns.db and ns.db[l.db]
            ns.Print(string.format("  |cffffd24d%s|r  %s  (%d lines)", l.key, l.label, lg and #lg or 0))
        end
        return
    end
    local def = logDef(cat)
    if not def then ns.Print("No log called \"" .. cat .. "\". Use /yrt logs to see the list.") return end
    local lg = ns.db and ns.db[def.db] or {}
    if arg == "clear" then
        if ns.db then ns.db[def.db] = {} end
        ns.Print("Cleared the " .. def.key .. " log.")
        return
    end
    local n = tonumber(arg) or 40
    if #lg == 0 then ns.Print("The " .. def.key .. " log is empty.") return end
    ns.Print(string.format("%s log (last %d of %d lines):", def.key, math.min(n, #lg), #lg))
    for i = math.max(1, #lg - n + 1), #lg do ns.Print("|cff888888" .. lg[i] .. "|r") end
end

local function safe(v)
    if type(issecretvalue) == "function" and issecretvalue(v) then return nil end
    return v
end

local function baseName(n)
    n = safe(n)
    if type(n) ~= "string" then return nil end
    -- Only a trailing "-Realm" is removed. A name that itself contains a hyphen or a space stays whole.
    local base, realm = string.match(n, "^(.+)%-([^%-]+)$")
    if base then
        local mine = {}
        for _, fn in ipairs({ "GetNormalizedRealmName", "GetRealmName" }) do
            local f = _G[fn]
            if type(f) == "function" then
                local ok, r = pcall(f)
                if ok and type(r) == "string" then mine[string.lower((string.gsub(r, "[%s%-']", "")))] = true end
            end
        end
        if mine[string.lower((string.gsub(realm, "[%s%-']", "")))] then return base end
    end
    return n
end

ns.BaseName = baseName

local function inCombat()
    return type(InCombatLockdown) == "function" and InCombatLockdown()
end

-- Current group as { index, name (lowercase), display, subgroup, class, level, online }.
-- In a party (not a raid) everybody counts as group 1 and index is nil.
-- WoW Forever hands out a player as "First" or "First Last" depending on the call. The raid roster gives just the first
-- name, so a short name is widened: first to what GetUnitName reports for that unit, then to the guild roster's full name
-- when exactly one guildmate has that first name.
local fullCache = { src = nil, n = -1, map = {} }
local function guildFullNames()
    local S = ns.Specs
    local roster = S and S.roster
    if type(roster) ~= "table" then return fullCache.map end
    if fullCache.src ~= roster or fullCache.n ~= #roster then
        local count, map = {}, {}
        for _, m in ipairs(roster) do
            local f = string.match(m.key or "", "^(%S+)%s")
            if f then count[f] = (count[f] or 0) + 1 map[f] = m end
        end
        for f, c in pairs(count) do if c > 1 then map[f] = nil end end
        fullCache = { src = roster, n = #roster, map = map }
    end
    return fullCache.map
end

local function fullDisplay(name, unit)
    local best = name
    if unit and GetUnitName then
        local ok, full = pcall(GetUnitName, unit, false)
        full = ok and safe(full) or nil
        if type(full) == "string" then
            full = baseName(full)
            if full and #full > #best then best = full end
        end
    end
    if not string.find(best, "%s") then
        local m = guildFullNames()[string.lower(best)]
        if m and m.name then best = m.name end
    end
    return best
end
ns.FullDisplayName = fullDisplay

function ns.ReadGroup()
    local out = {}
    if IsInRaid() then
        for i = 1, GetNumGroupMembers() do
            local name, rank, subgroup, level, _, fileName, _, online = GetRaidRosterInfo(i)
            name = baseName(name)
            if name then
                out[#out + 1] = {
                    index = i, unit = "raid" .. i, name = string.lower(name), display = fullDisplay(name, "raid" .. i), rank = safe(rank) or 0,
                    subgroup = safe(subgroup) or 1, class = safe(fileName),
                    level = safe(level), online = safe(online) ~= false,
                }
            end
        end
    else
        local units = { "player" }
        if IsInGroup() then
            for i = 1, 4 do units[#units + 1] = "party" .. i end
        end
        for _, unit in ipairs(units) do
            if UnitExists(unit) then
                local name = baseName(UnitName(unit))
                if name then
                    local _, fileName = UnitClass(unit)
                    out[#out + 1] = {
                        unit = unit, name = string.lower(name), display = fullDisplay(name, unit), subgroup = 1,
                        rank = (safe(UnitIsGroupLeader(unit)) == true) and 2 or 0,
                        class = safe(fileName), level = safe(UnitLevel(unit)),
                        online = safe(UnitIsConnected(unit)) ~= false,
                    }
                end
            end
        end
    end
    return out
end

function ns.PlayerKey()
    local n = baseName(UnitName("player"))
    return n and string.lower(n) or nil
end

-- The running group-move ticker. Declared up here so every function below shares it (a later declaration left the
-- earlier functions writing a global the stop code never saw, so a finished re-order kept printing forever).
local applyTicker
function ns.StopApply() if applyTicker then applyTicker:Cancel() applyTicker = nil end end

-- Run the next step once the game has told us the raid changed (GROUP_ROSTER_UPDATE, quiet for 0.3 s), or after 2.5 s if
-- no news came. This is what makes the moves fast: a whole batch goes out, then one wait, instead of a wait per move.
local rosterWait
local function newRun() return { c = false, Cancel = function(self) self.c = true if rosterWait and rosterWait.run == self then rosterWait = nil end end } end
local function waitRoster(run, fn)
    local w = { run = run, done = false }
    local function fire()
        if w.done then return end
        w.done = true
        if rosterWait == w then rosterWait = nil end
        if not run.c then fn() end
    end
    w.kick = function()
        if w.timer then w.timer:Cancel() end
        w.timer = C_Timer.NewTimer(0.3, fire)
    end
    rosterWait = w
    C_Timer.After(2.5, fire)
end
local rosterEvents = CreateFrame("Frame")
pcall(rosterEvents.RegisterEvent, rosterEvents, "GROUP_ROSTER_UPDATE")
rosterEvents:SetScript("OnEvent", function() if rosterWait then rosterWait.kick() end end)
function ns.ApplyRunning() return applyTicker ~= nil end

function ns.CanManage()
    if not IsInGroup() then return true end
    if (safe(UnitIsGroupLeader("player")) == true) or (safe(UnitIsGroupAssistant("player")) == true) then return true end
    -- fallbacks: the roster rank (2 leader, 1 assistant) and the older global helpers
    if IsInRaid() and GetRaidRosterInfo then
        for i = 1, GetNumGroupMembers() do
            local name, rank = GetRaidRosterInfo(i)
            if name and UnitIsUnit("raid" .. i, "player") then return (safe(rank) or 0) >= 1 end
        end
    end
    if type(IsRaidLeader) == "function" and safe(IsRaidLeader()) then return true end
    if type(IsRaidOfficer) == "function" and safe(IsRaidOfficer()) then return true end
    return false
end

-- One group move through the game, with the error shown instead of swallowed.
-- kind "set": a = raid index, b = group.  kind "swap": a, b = raid indexes.
function ns.RaidMove(kind, a, b)
    local fn
    if kind == "set" then fn = SetRaidSubgroup or (C_PartyInfo and C_PartyInfo.SetRaidSubgroup)
    else fn = SwapRaidSubgroup or (C_PartyInfo and C_PartyInfo.SwapRaidSubgroup) end
    if type(fn) ~= "function" then ns.Print("This client has no raid-group API for addons.") return false end
    local ok, err = pcall(fn, a, b)
    if not ok then ns.Print("The game refused the move: " .. tostring(err)) return false end
    return true
end

-- /yrt groups move <name> <group>: the same call MRT makes, then checks what the game did; falls back to C_PartyInfo.
function ns.GroupsMoveTest(arg)
    local name, g = string.match(arg or "", "^%s*(.-)%s+(%d)%s*$")
    if name then name = string.gsub(name, "^[\"']+", ""); name = string.gsub(name, "[\"']+$", "") end
    g = tonumber(g)
    if not name or not g or g < 1 or g > 8 then ns.Print("Use: /yrt groups move <name> <group 1-8>") return end
    local target
    for _, c in ipairs(ns.ReadGroup()) do if c.name == string.lower(name) or string.lower(c.display) == string.lower(name) then target = c end end
    if not target then ns.Print("No raid member called " .. name .. ".") return end
    local function now()
        for _, c in ipairs(ns.ReadGroup()) do if c.name == target.name then return c.subgroup end end
    end
    ns.StopApply()
    for _, m in ipairs(ns.WhoMovesBack()) do ns.Print("Note: " .. m) end
    C_Timer.After(4, function()
        if now() ~= g then ns.Print(target.display .. " was moved back to group " .. tostring(now()) .. " by something else. If YRT auto-arrange is off, it is another addon (MRT Raid Groups? disable it and test again).") end
    end)
    ns.Print(target.display .. " is in group " .. target.subgroup .. " (raid index " .. target.index .. "). Asking the game for group " .. g .. "...")
    local okG, errG = pcall(SetRaidSubgroup, target.index, g)
    if not okG then ns.Print("SetRaidSubgroup error: " .. tostring(errG)) end
    C_Timer.After(1.2, function()
        if now() == g then ns.Print("Worked with SetRaidSubgroup. Group is now " .. g .. ".") return end
        ns.Print("SetRaidSubgroup did nothing (group " .. tostring(now()) .. ").")
        local alt = C_PartyInfo and C_PartyInfo.SetRaidSubgroup
        if not alt then ns.Print("No C_PartyInfo.SetRaidSubgroup to try.") return end
        local okA, errA = pcall(alt, target.index, g)
        if not okA then ns.Print("C_PartyInfo.SetRaidSubgroup error: " .. tostring(errA)) end
        C_Timer.After(1.2, function()
            if now() == g then ns.Print("Worked with C_PartyInfo.SetRaidSubgroup. Group is now " .. g .. ".")
            else ns.Print("Neither call moved them (group " .. tostring(now()) .. "). The game is refusing it.") end
        end)
    end)
end

-- Put the players of ONE group in a wanted order. The game has no "swap places inside a group" call, but a player who is
-- moved into a group lands last, so: move everybody out of the group, then back in one by one in the wanted order.
-- Needs enough free slots in the other groups for the whole group to wait there.
function ns.ReorderGroupSlow(g, wanted, done)
    if inCombat() then ns.Print("You are in combat. Try again after the fight.") return end
    if not IsInRaid() or not ns.CanManage() then ns.Print("You need to be in a raid as leader or assistant.") return end
    if ns.db and ns.db.groupAuto then
        ns.Print("Turn off \"Keep the raid arranged like this layout\" first, it would undo the re-ordering.")
        return
    end
    local cur = ns.ReadGroup()
    local count, mine = {}, {}
    for i = 1, 8 do count[i] = 0 end
    for _, c in ipairs(cur) do
        count[c.subgroup] = (count[c.subgroup] or 0) + 1
        if c.subgroup == g then mine[#mine + 1] = c.name end
    end
    local room = 0
    for i = 1, 8 do if i ~= g then room = room + (5 - count[i]) end end
    if room < #mine then
        ns.Print("Not enough free slots in the other groups to re-order group " .. g .. " (" .. #mine .. " players, " .. room .. " free). Free up some slots first.")
        return
    end
    ns.StopApply()
    local listed = {}
    for _, n in ipairs(wanted) do listed[n] = true end
    local full = {}
    for _, n in ipairs(wanted) do full[#full + 1] = n end
    for _, n in ipairs(mine) do if not listed[n] then full[#full + 1] = n end end
    wanted = full
    -- plan: out moves, then in moves
    local ops, free = {}, {}
    for i = 1, 8 do free[i] = (i ~= g) and (5 - count[i]) or 0 end
    for _, name in ipairs(mine) do
        for i = 1, 8 do
            if free[i] > 0 then free[i] = free[i] - 1 ops[#ops + 1] = { name = name, to = i } break end
        end
    end
    for _, name in ipairs(wanted) do ops[#ops + 1] = { name = name, to = g } end
    local k, waits, fired = 1, 0, false
    local function find(name) for _, c in ipairs(ns.ReadGroup()) do if c.name == name then return c end end end
    local function stop(msg) ns.StopApply() if msg then ns.Print(msg) end if ns.RefreshUI then ns.RefreshUI() end end
    applyTicker = C_Timer.NewTicker(0.6, function()
        if inCombat() then stop("Combat started. Stopped re-ordering; some players may be waiting in other groups.") return end
        local op = ops[k]
        if not op then
            local order = {}
            for _, c in ipairs(ns.ReadGroup()) do if c.subgroup == g then order[#order + 1] = c end end
            table.sort(order, function(x, y) return x.index < y.index end)
            local names = {}
            for _, c in ipairs(order) do names[#names + 1] = c.display end
            stop("Group " .. g .. " now reads: " .. table.concat(names, ", "))
            if done then done(true) end
            return
        end
        local p = find(op.name)
        if not p then stop("A player left the raid. Stopped re-ordering.") return end
        if fired then
            if p.subgroup == op.to then k, fired, waits = k + 1, false, 0 return end
            waits = waits + 1
            if waits > 6 then stop("The game did not move " .. p.display .. ". Stopped re-ordering.") end
            return
        end
        if p.subgroup == op.to then k = k + 1 return end
        if not ns.RaidMove("set", p.index, op.to) then stop() return end
        fired = true
    end, 200)
end

-- Fast version: everybody out in one batch, everybody back in the wanted order in one batch (the game handles the calls in
-- the order they are made, and a player who is moved in lands last). If the result is not the wanted order it falls back
-- to the slow one-move-at-a-time version above.
function ns.ReorderGroup(g, wanted, done)
    if inCombat() then ns.Print("You are in combat. Try again after the fight.") return end
    if not IsInRaid() or not ns.CanManage() then ns.Print("You need to be in a raid as leader or assistant.") return end
    if ns.db and ns.db.groupAuto then
        ns.Print("Turn off \"Keep the raid arranged like this layout\" first, it would undo the re-ordering.")
        return
    end
    local cur = ns.ReadGroup()
    local count, mine, inMine = {}, {}, {}
    for i = 1, 8 do count[i] = 0 end
    for _, c in ipairs(cur) do
        count[c.subgroup] = (count[c.subgroup] or 0) + 1
        if c.subgroup == g then mine[#mine + 1] = c.name inMine[c.name] = true end
    end
    local room = 0
    for i = 1, 8 do if i ~= g then room = room + (5 - count[i]) end end
    if room < #mine then
        ns.Print("Not enough free slots in the other groups to re-order group " .. g .. " (" .. #mine .. " players, " .. room .. " free). Free up some slots first.")
        return
    end
    local listed, full = {}, {}
    for _, n in ipairs(wanted) do listed[n] = true full[#full + 1] = n end
    for _, n in ipairs(mine) do if not listed[n] then full[#full + 1] = n end end
    local function order()
        local o = {}
        for _, c in ipairs(ns.ReadGroup()) do if c.subgroup == g then o[#o + 1] = c end end
        table.sort(o, function(x, y) return x.index < y.index end)
        return o
    end
    local function matches()
        local o = order()
        if #o ~= #full then return false end
        for i, c in ipairs(o) do if c.name ~= full[i] then return false end end
        return true
    end
    if matches() then if done then done(true) end return end
    ns.StopApply()
    local run = newRun()
    applyTicker = run
    local function stop(msg)
        run.c = true
        if applyTicker == run then applyTicker = nil end
        if msg then ns.Print(msg) end
        if ns.RefreshUI then ns.RefreshUI() end
    end
    local function slow(why)
        if run.c then return end
        stop()
        ns.Print(why .. " Trying again one move at a time.")
        ns.ReorderGroupSlow(g, full, done)
    end
    local function find(list, name) for _, c in ipairs(list) do if c.name == name then return c end end end
    local free = {}
    for i = 1, 8 do free[i] = (i ~= g) and (5 - count[i]) or 0 end
    for _, name in ipairs(mine) do
        local dest
        for i = 1, 8 do if free[i] > 0 then free[i] = free[i] - 1 dest = i break end end
        local p = find(cur, name)
        if not p or not dest or not ns.RaidMove("set", p.index, dest) then stop() return end
    end
    waitRoster(run, function()
        if inCombat() then stop("Combat started. Stopped re-ordering; some players may be waiting in other groups.") return end
        local now = ns.ReadGroup()
        for _, c in ipairs(now) do
            if c.subgroup == g and inMine[c.name] then slow("The players did not all leave group " .. g .. ".") return end
        end
        for _, name in ipairs(full) do
            local p = find(now, name)
            if not p then stop("A player left the raid. Stopped re-ordering.") return end
            if not ns.RaidMove("set", p.index, g) then stop() return end
        end
        waitRoster(run, function()
            if matches() then
                local names = {}
                for _, c in ipairs(order()) do names[#names + 1] = c.display end
                stop("Group " .. g .. " now reads: " .. table.concat(names, ", "))
                if done then done(true) end
            else
                slow("The order did not come out as planned.")
            end
        end)
    end)
end

-- Who could move people back after a manual move: YRT's own auto-arrange or a running apply, or another addon (MRT).
function ns.WhoMovesBack()
    local who = {}
    if ns.db and ns.db.groupAuto then who[#who + 1] = "YRT auto-arrange is ON for layout \"" .. ns.db.groupAuto .. "\" (Groups page > Saved layout > untick it)" end
    if ns.ApplyRunning and ns.ApplyRunning() then who[#who + 1] = "a YRT Apply is still running" end
    return who
end

function ns.GroupsDebug()
    local w = ns.WhoMovesBack()
    ns.Print("YRT could move people back: " .. (#w > 0 and table.concat(w, "; ") or "no (auto-arrange off, no apply running)"))
    ns.Print("Raid groups check: IsInRaid=" .. tostring(IsInRaid()) .. ", members=" .. tostring(GetNumGroupMembers())
        .. ", leader=" .. tostring(UnitIsGroupLeader("player")) .. ", assistant=" .. tostring(UnitIsGroupAssistant("player"))
        .. ", can manage=" .. tostring(ns.CanManage()) .. ", combat=" .. tostring(inCombat()))
    ns.Print("API: SetRaidSubgroup=" .. type(SetRaidSubgroup) .. ", SwapRaidSubgroup=" .. type(SwapRaidSubgroup)
        .. ", C_PartyInfo=" .. type(C_PartyInfo))
    for _, c in ipairs(ns.ReadGroup()) do
        ns.Print(c.index .. " " .. c.display .. " group " .. c.subgroup .. " rank " .. tostring(c.rank))
    end
end

local function currentRaid(idx)
    if not ns.plan then
        ns.Print("No plan loaded. Open /yrt and use the Import page.")
        return nil
    end
    local raid = ns.plan.raids[idx or ns.raidIndex or 1]
    if not raid then ns.Print("That raid number is not in the plan.") end
    return raid
end

-- ---------------------------------------------------------------- group moves
function ns.ApplyGroups(idx)
    local raid = currentRaid(idx)
    if not raid then return end
    return ns.ApplyTargets(ns.TargetsFor(raid))
end

-- targets: { [lowercase name] = subgroup }. Moves players one step at a time until the raid matches.
function ns.ApplyTargets(targets, silent, done)
    local Print = silent and function() end or ns.Print
    local function finish(ok) if done then done(ok) end end
    if inCombat() then Print("You are in combat. Try again after the fight.") return end
    if not IsInRaid() then
        Print("You are not in a raid group yet. Invite the players first (Invite missing), then Apply.")
        return
    end
    if not ns.CanManage() then
        Print("You need to be raid leader or assistant to move players between groups.")
        return
    end
    local setSub = SetRaidSubgroup or (C_PartyInfo and C_PartyInfo.SetRaidSubgroup)
    local swapSub = SwapRaidSubgroup or (C_PartyInfo and C_PartyInfo.SwapRaidSubgroup)
    if not setSub or not swapSub then
        ns.Print("This client has no raid-group API for addons. Use 'Print moves' and move players by hand.")
        return
    end

    ns.StopApply()
    local run = newRun()
    applyTicker = run
    local passes, moved, lastSig, repeats = 0, 0, nil, 0
    local function stop() run.c = true if applyTicker == run then applyTicker = nil end end
    local function pass()
        if run.c then return end
        passes = passes + 1
        if passes > 40 or inCombat() then
            stop()
            Print("Stopped after " .. moved .. " move(s). Run Apply again to continue.")
            if ns.RefreshUI then ns.RefreshUI() end
            finish(false)
            return
        end
        local list = ns.NextMoves(targets, ns.ReadGroup())
        if #list == 0 then
            stop()
            Print("Raid groups match the plan (" .. moved .. " move(s)).")
            if ns.RefreshUI then ns.RefreshUI() end
            finish(true)
            return
        end
        local parts = {}
        for _, mv in ipairs(list) do parts[#parts + 1] = mv.kind .. ":" .. tostring(mv.index or mv.a) .. ":" .. tostring(mv.group or mv.b) end
        local sig = table.concat(parts, ",")
        if sig == lastSig then repeats = repeats + 1 else repeats = 0 end
        lastSig = sig
        if repeats >= 2 then
            stop()
            Print("The game is not applying group changes (blocked or lagging). Use 'Print moves' instead.")
            finish(false)
            return
        end
        for _, mv in ipairs(list) do
            local okMove
            if mv.kind == "set" then okMove = ns.RaidMove("set", mv.index, mv.group) else okMove = ns.RaidMove("swap", mv.a, mv.b) end
            if not okMove then stop() finish(false) return end
            moved = moved + 1
        end
        waitRoster(run, pass)
    end
    pass()
end

function ns.PrintMoves(idx)
    local raid = currentRaid(idx)
    if not raid then return end
    local status = ns.BuildStatus(raid, ns.ReadGroup())
    local lines = 0
    for gi, party in ipairs(raid.parties) do
        for si, m in ipairs(party) do
            local s = status[gi][si]
            if s.state == "move" then
                ns.Print(m.name .. ": group " .. s.cur .. " -> group " .. gi)
                lines = lines + 1
            elseif s.state == "missing" then
                ns.Print(m.name .. ": not in the group (planned for group " .. gi .. ")")
                lines = lines + 1
            end
        end
    end
    if lines == 0 then ns.Print("Everyone planned for this raid is already in the right group.") end
end

-- ---------------------------------------------------------------- invites
function ns.InviteMissing(idx)
    local raid = currentRaid(idx)
    if not raid then return end
    if IsInGroup() and not ns.CanManage() then
        ns.Print("You need to be party leader or raid assistant to invite.")
        return
    end
    local invite = (C_PartyInfo and C_PartyInfo.InviteUnit) or InviteUnit
    if not invite then ns.Print("No invite API found on this client.") return end

    local here, selfKey = {}, ns.PlayerKey()
    for _, c in ipairs(ns.ReadGroup()) do here[c.name] = true end
    local missing = {}
    for _, party in ipairs(raid.parties) do
        for _, m in ipairs(party) do
            if not here[m.key] and m.key ~= selfKey then missing[#missing + 1] = m.name end
        end
    end
    if #missing == 0 then ns.Print("Nobody is missing from this raid.") return end

    if IsInGroup() and not IsInRaid() and (#missing + #ns.ReadGroup()) > 5 then
        local convert = (C_PartyInfo and C_PartyInfo.ConvertToRaid) or ConvertToRaid
        if convert then convert() end
    end
    ns.Print("Inviting " .. #missing .. " player(s)...")
    for i, name in ipairs(missing) do
        C_Timer.After((i - 1) * 0.4, function() invite(name) end)
    end
end

-- ---------------------------------------------------------------- exports
-- Rows are "Name<TAB>Class - Spec". Pasted into the sheet's Roster tab at A2: Character (A), Main Build (B).
local function titleCase(token)
    if not token then return "?" end
    return string.sub(token, 1, 1) .. string.lower(string.sub(token, 2))
end

-- Spec of your own character from the talent tabs (the game does not tell addons anybody else's spec).
local function ownSpec()
    if type(GetNumTalentTabs) ~= "function" or type(GetTalentTabInfo) ~= "function" then return nil end
    local best, bestPts = nil, 0
    local ok = pcall(function()
        for i = 1, GetNumTalentTabs() do
            local name, _, pts = GetTalentTabInfo(i)
            pts = tonumber(safe(pts)) or 0
            if safe(name) and pts > bestPts then best, bestPts = safe(name), pts end
        end
    end)
    return ok and best or nil
end

-- Row = Name (column A), then "Class - Spec" (column B, Main Build). Nothing else.
local function exportLine(name, class)
    local spec = (ns.PlayerKey and string.lower(name) == ns.PlayerKey()) and ownSpec() or nil
    return name .. "\t" .. titleCase(class) .. " - " .. (spec or "?")
end

function ns.ExportRaid(minLevel)
    local rows = {}
    for _, c in ipairs(ns.ReadGroup()) do
        if (tonumber(c.level) or 0) >= (minLevel or 1) then
            rows[#rows + 1] = { c.display, exportLine(c.display, c.class) }
        end
    end
    table.sort(rows, function(a, b) return a[1] < b[1] end)
    local out = {}
    for i, r in ipairs(rows) do out[i] = r[2] end
    return table.concat(out, "\n"), #out
end

function ns.ExportGuild(minLevel, callback)
    if not IsInGuild() then callback(nil, "You are not in a guild.") return end
    if C_GuildInfo and C_GuildInfo.GuildRoster then C_GuildInfo.GuildRoster()
    elseif GuildRoster then GuildRoster() end
    C_Timer.After(1.5, function()
        local rows = {}
        for i = 1, GetNumGuildMembers() do
            local name, _, _, level, _, _, _, _, _, _, classFile = GetGuildRosterInfo(i)
            name = baseName(name)
            level = safe(level)
            if name and (tonumber(level) or 0) >= (minLevel or 1) then
                rows[#rows + 1] = { name, exportLine(name, safe(classFile)) }
            end
        end
        table.sort(rows, function(a, b) return a[1] < b[1] end)
        local out = {}
        for i, r in ipairs(rows) do out[i] = r[2] end
        callback(table.concat(out, "\n"), #out)
    end)
end
