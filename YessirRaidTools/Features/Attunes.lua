-- Attunes.lua: attunement tracking for guild leadership. Every player's addon reads which step of an attunement quest chain
-- the player is on (from the quest log and the completed-quest flags) and tells the guild in the background, out of combat.
-- The leader's page (Pages/PageAttune.lua) lists everyone who reported. The approach follows the Attune addon: a table of
-- quest chains per faction, "done" read from the completed-quest flags, "doing" from the quest log.
--
-- To add an attunement: add an entry to A.DEFS below (a key, a name, the finishing item and one chain per faction).
-- Use /yrt attune me in game to see how the chain reads for your own character.
local addonName, ns = ...

local A = {}
ns.Attunes = A

local function safe(v)
    if type(issecretvalue) == "function" and issecretvalue(v) then return nil end
    return v
end
local function nowT() return (time and time()) or 0 end
local function after(d, f) if C_Timer and C_Timer.After then C_Timer.After(d, f) else f() end end
local function changed() if ns.RefreshAttune then ns.RefreshAttune() end end
local function baseKey(name)
    local b = ns.BaseName and ns.BaseName(name) or string.match(tostring(name), "^[^-]+") or tostring(name)
    return string.lower(b), b
end

-- Guild ranks (the game's rank index: 0 is the Guild Master). Ranks 0 and 1 may ask for reports and send reminders; members
-- of ranks 0 to 3 are checked (rank 4 and below is the social ranks and is ignored): their addon reports (mandatory, no setting) and shows the reminder banner.
-- The addon of whoever receives a request or reminder checks the sender's rank in the guild roster before it does anything.
A.SEND_RANKS = { [0] = true, [1] = true }
A.CHECK_RANKS = { [0] = true, [1] = true, [2] = true, [3] = true }

local function myRankIndex()
    if not GetGuildInfo then return nil end
    local ok, _, _, rankIndex = pcall(GetGuildInfo, "player")
    if not ok then return nil end
    return tonumber(safe(rankIndex))
end

function A.CanLead() return ns.IsLeadershipRank() end
function A.IsChecked() local r = myRankIndex() return r ~= nil and A.CHECK_RANKS[r] == true end

function A.SenderOk(sender)
    local S = ns.Specs
    if not S then return false end
    local key = baseKey(sender)
    for pass = 1, 2 do
        for _, m in ipairs(S.roster or {}) do
            if m.key == key then return A.SEND_RANKS[tonumber(m.rankIndex)] == true end
        end
        if pass == 1 and S.ReadRoster then S.ReadRoster() end
    end
    return false
end

-- ------------------------------------------------------------------ the chains
local function one(id, name) return { name = name, quests = { { id, name } } } end

-- Quest IDs are the ones the WoW Forever quest database uses (checked against two WoW Forever Onyxia guides).
-- Alliance: the first "The True Masters" is the only one of the two with a confirmed ID, the second one is not tracked;
-- a player on it still reads as step 2 because the next step is picked up from it. Horde: the optional new breadcrumb
-- "Blood and Thunder" is left out on purpose (it can be skipped).
A.DEFS = {
    {
        key = "ony", name = "Onyxia's Lair", item = 16309, itemName = "Drakefire Amulet", minLevel = 55,
        chains = {
            Alliance = {
                one(4182, "Dragonkin Menace"),
                one(4183, "The True Masters"),
                one(4241, "Marshal Windsor"),
                one(4242, "Abandoned Hope"),
                one(4264, "A Crumpled Up Note"),
                one(4282, "A Shred of Hope"),
                one(4322, "Jail Break!"),
                one(6402, "Stormwind Rendezvous"),
                one(6403, "The Great Masquerade"),
                one(6501, "The Dragon's Eye"),
                one(6502, "Drakefire Amulet"),
            },
            Horde = {
                one(4903, "Warlord's Command"),
                one(4941, "Eitrigg's Wisdom"),
                one(4974, "For The Horde!"),
                one(6566, "What the Wind Carries"),
                one(6567, "The Champion of the Horde"),
                one(6568, "The Testament of Rexxar"),
                one(6569, "Oculus Illusions"),
                one(6570, "Emberstrife"),
                { name = "The Test of Skulls", quests = {
                    { 6582, "The Test of Skulls, Scryer" }, { 6583, "The Test of Skulls, Somnus" },
                    { 6584, "The Test of Skulls, Chronalis" }, { 6585, "The Test of Skulls, Axtroz" } } },
                one(6601, "Ascension"),
                one(6602, "Blood of the Black Dragon Champion"),
            },
        },
    },
    {
        -- One quest for both factions: Lothos Riftwaker (outside Blackrock Depths) sends you to pick up a Core Fragment inside
        -- Blackrock Depths and turn it in. 7848 is the classic quest ID; 7487 is the later rewrite of the same quest, so
        -- either one counts (any = true). The quest objective ("Core Fragment x/1") shows in the tooltip while it is in the log.
        key = "mc", name = "Molten Core", minLevel = 55,
        chains = "both",
        steps = {
            { name = "Attunement to the Core", any = true, quests = { { 7848, "Attunement to the Core" }, { 7487, "Attunement to the Core" } } },
        },
    },
}
for _, d in ipairs(A.DEFS) do
    if d.chains == "both" then d.chains = { Alliance = d.steps, Horde = d.steps } end
end

function A.Def(key)
    for _, d in ipairs(A.DEFS) do if d.key == key then return d end end
    return nil
end

-- ------------------------------------------------------------------ reading the game
local function completed(id)
    local f = (C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted) or IsQuestFlaggedCompleted
    if not f then return false end
    local ok, r = pcall(f, id)
    return ok and r == true
end

local function inLog(id)
    local f = C_QuestLog and C_QuestLog.GetLogIndexForQuestID
    if f then
        local ok, r = pcall(f, id)
        return ok and type(r) == "number" and r > 0
    end
    if GetQuestLogIndexByID then
        local ok, r = pcall(GetQuestLogIndexByID, id)
        return ok and type(r) == "number" and r > 0
    end
    return false
end

-- "Black Dragonspawn Eye: 12/20" style lines for a quest in the log
local function objectiveText(id)
    local f = C_QuestLog and C_QuestLog.GetQuestObjectives
    if not f then return "" end
    local ok, list = pcall(f, id)
    if not ok or type(list) ~= "table" then return "" end
    local out = {}
    for _, o in ipairs(list) do
        local text = safe(o.text)
        if type(text) == "string" and text ~= "" then
            local have, need = tonumber(safe(o.numFulfilled)), tonumber(safe(o.numRequired))
            if need and need > 1 and not string.find(text, "%d+/%d+") then text = text .. " " .. (have or 0) .. "/" .. need end
            out[#out + 1] = text
        end
    end
    return table.concat(out, " / ")
end

local function haveItem(id)
    local f = (C_Item and C_Item.GetItemCount) or GetItemCount
    if not f then return false end
    local ok, n = pcall(f, id, true)
    return ok and (tonumber(n) or 0) > 0
end

local function myFaction()
    local ok, f = pcall(UnitFactionGroup, "player")
    f = ok and safe(f) or nil
    if f == "Alliance" or f == "Horde" then return f end
    return nil
end

-- Reads one chain. Returns { step, total, state, q (quest name), d (detail) }.
-- state: D finished, L the step's quest is in the log, P the step is next but not picked up, N not started.
function A.ScanChain(def, chain)
    local total = #chain
    if def.item and haveItem(def.item) then
        return { step = total, total = total, state = "D", q = def.itemName or chain[total].name, d = "" }
    end
    local lastDone, lastLog = 0, 0
    local stepInfo = {}
    for i, st in ipairs(chain) do
        local doneN, logged = 0, {}
        for _, qd in ipairs(st.quests) do
            if completed(qd[1]) then doneN = doneN + 1
            elseif inLog(qd[1]) then logged[#logged + 1] = qd end
        end
        local full = (st.any and doneN > 0) or doneN == #st.quests
        stepInfo[i] = { done = doneN, count = #st.quests, logged = logged, multi = #st.quests > 1 and not st.any }
        if full then lastDone = i end
        if #logged > 0 then lastLog = i end
    end
    if lastDone >= total then
        return { step = total, total = total, state = "D", q = def.itemName or chain[total].name, d = "" }
    end
    local cur = math.min(total, math.max(lastLog, lastDone + 1))
    local st, info = chain[cur], stepInfo[cur]
    local rec = { step = cur, total = total }
    if #info.logged > 0 then
        rec.state = "L"
        local names, obj = {}, {}
        for _, qd in ipairs(info.logged) do
            names[#names + 1] = qd[2]
            local t = objectiveText(qd[1])
            if t ~= "" then obj[#obj + 1] = t end
        end
        rec.q = table.concat(names, ", ")
        rec.d = table.concat(obj, " / ")
        if info.multi then rec.d = info.done .. "/" .. info.count .. " done" .. (rec.d ~= "" and (". " .. rec.d) or "") end
    else
        rec.state = (cur == 1 and lastDone == 0 and lastLog == 0) and "N" or "P"
        local names = {}
        if not st.any then
            for _, qd in ipairs(st.quests) do if not completed(qd[1]) then names[#names + 1] = qd[2] end end
        end
        rec.q = (#names > 0 and table.concat(names, ", ")) or st.name
        rec.d = info.multi and (info.done .. "/" .. info.count .. " done") or ""
    end
    return rec
end

local function myLevel()
    local ok, lv = pcall(UnitLevel, "player")
    return ok and tonumber(safe(lv)) or 0
end

-- my progress in every attunement that has a chain for my faction. Characters below the attunement's minimum level
-- (55: the level the first quests can be picked up) are not reported at all.
function A.ScanMine()
    local fac = myFaction()
    local out = {}
    if not fac then return out, nil end
    local lv = myLevel()
    for _, def in ipairs(A.DEFS) do
        local chain = def.chains[fac]
        if chain and lv >= (def.minLevel or 0) then out[def.key] = A.ScanChain(def, chain) end
    end
    return out, fac
end

-- ------------------------------------------------------------------ encoding
local function split(s, sep)
    local out, i = {}, 1
    while true do
        local a, b = string.find(s, sep, i, true)
        if not a then out[#out + 1] = string.sub(s, i) break end
        out[#out + 1] = string.sub(s, i, a - 1)
        i = b + 1
    end
    return out
end

-- who;key:fac:step:total:state:quest:detail,key:...  (every text is escaped, so ; , : never appear inside one)
function A.Encode(who, fac, recs)
    local parts = {}
    for _, def in ipairs(A.DEFS) do
        local r = recs[def.key]
        if r then
            parts[#parts + 1] = table.concat({ def.key, string.sub(fac or "?", 1, 1), r.step, r.total, r.state, ns.Esc(r.q or ""), ns.Esc(r.d or "") }, ":")
        end
    end
    return ns.Esc(who) .. ";" .. table.concat(parts, ",")
end

-- returns who, fac ("Alliance"/"Horde"/nil), { key = rec } or nil
function A.Decode(payload)
    local whoRaw, rest = string.match(payload or "", "^([^;]*);(.*)$")
    if not whoRaw then return nil end
    local who = ns.Unesc(whoRaw)
    local recs, fac = {}, nil
    for _, one in ipairs(split(rest, ",")) do
        local f = split(one, ":")
        local key, fc, step, total, state = f[1], f[2], tonumber(f[3]), tonumber(f[4]), f[5]
        if key and A.Def(key) and step and total and total >= 1 and total <= 99 and step >= 0 and step <= total
            and (state == "D" or state == "L" or state == "P" or state == "N") then
            recs[key] = { step = step, total = total, state = state,
                q = string.sub(ns.Unesc(f[6] or ""), 1, 80), d = string.sub(ns.Unesc(f[7] or ""), 1, 160) }
            if fc == "A" then fac = "Alliance" elseif fc == "H" then fac = "Horde" end
        end
    end
    return who, fac, recs
end

-- ------------------------------------------------------------------ saved reports
local function store()
    if not ns.db then return {} end
    ns.db.attunes = ns.db.attunes or {}
    return ns.db.attunes
end

local function myName()
    return (ns.Deaths and ns.Deaths.MyName and ns.Deaths.MyName()) or (UnitName and UnitName("player")) or ""
end

function A.Save(name, fac, recs)
    local key, shown = baseKey(name)
    if key == "" then return end
    store()[key] = { name = shown, fac = fac, t = nowT(), list = recs }
end

function A.Reset() if ns.db then ns.db.attunes = {} end changed() end

-- Rows for the page: everyone who reported, joined with the guild roster (class, level, rank, online).
function A.Rows(defKey, onlineOnly)
    local minLevel = (A.Def(defKey) or {}).minLevel or 0
    local S = ns.Specs
    local roster = (S and S.roster) or {}
    local byKey = {}
    for _, m in ipairs(roster) do byKey[m.key] = m end
    local out = {}
    for key, e in pairs(store()) do
        local m = byKey[key]
        local keep = m ~= nil and A.CHECK_RANKS[tonumber(m.rankIndex)] == true and (tonumber(m.level) or 99) >= minLevel
        if keep and (not onlineOnly or (m and m.online)) then
            local rec = e.list and e.list[defKey]
            if rec then
                out[#out + 1] = { key = key, name = e.name, m = m, e = e, rec = rec,
                    rank = rec.state == "D" and (rec.total + 1) or ((rec.state == "N") and 0 or rec.step) }
            end
        end
    end
    table.sort(out, function(a, b)
        if a.rank ~= b.rank then return a.rank > b.rank end
        return a.key < b.key
    end)
    return out
end

function A.Counts(rows)
    local done, doing, none = 0, 0, 0
    for _, r in ipairs(rows) do
        if r.rec.state == "D" then done = done + 1 elseif r.rec.state == "N" then none = none + 1 else doing = doing + 1 end
    end
    return done, doing, none
end

-- ------------------------------------------------------------------ sharing
local lastSig, lastSent, pending = nil, -1e9, false
local function inCombat()
    if InCombatLockdown and InCombatLockdown() then return true end
    if UnitAffectingCombat and UnitAffectingCombat("player") then return true end
    return false
end

-- read my progress, keep it for my own page, and (if sharing) tell the guild when it changed
function A.Update(force)
    if not A.IsChecked() then return false end
    local recs, fac = A.ScanMine()
    if not fac or next(recs) == nil then return false end
    local me = myName()
    if me ~= "" then A.Save(me, fac, recs) changed() end
    if not (IsInGuild and IsInGuild()) then return false end
    local payload = A.Encode(me, fac, recs)
    if inCombat() or (C_ChatInfo and C_ChatInfo.InChatMessagingLockdown and C_ChatInfo.InChatMessagingLockdown()) then
        pending = true
        return false
    end
    local t = (GetTime and GetTime()) or 0
    if not force and (payload == lastSig or t - lastSent < 30) then return false end
    lastSig, lastSent, pending = payload, t, false
    return ns.SendPayload("Z", payload, "GUILD") and true or false
end

ns.OnPayload.Z = function(sender, channel, payload)
    if channel ~= "GUILD" then return end
    local who, fac, recs = A.Decode(payload)
    if not who or not recs or next(recs) == nil then return end
    if who == "" then who = sender end
    A.Save(who, fac, recs)
    changed()
end

-- the leader asks every guildmate's addon for a fresh report; each answers after a short random wait
local askToken, lastAsk, answered = nil, -1e9, {}
function A.AskGuild()
    if not A.CanLead() then ns.Print("Asking for attunement reports is for guild ranks 0 and 1.") return false end
    if not (IsInGuild and IsInGuild()) then ns.Print("You are not in a guild.") return false end
    local t = (GetTime and GetTime()) or 0
    if t - lastAsk < 60 then ns.Print("Please wait a minute between requests.") return false end
    if C_ChatInfo and C_ChatInfo.InChatMessagingLockdown and C_ChatInfo.InChatMessagingLockdown() then
        ns.Print("Addon messages are locked right now (a fight is in progress).") return false
    end
    lastAsk = t
    askToken = string.format("%06x", math.random(0, 0xFFFFFF))
    if not ns.SendPayload("O", askToken, "GUILD", nil, true) then return false end
    A.Update(true)
    return true
end

ns.OnPayload.O = function(sender, channel, payload)
    if channel ~= "GUILD" then return end
    local token = string.match(payload or "", "^(%x+)")
    if not token or answered[token] or not A.IsChecked() or not A.SenderOk(sender) then return end
    answered[token] = true
    after(0.5 + math.random() * 8, function() A.Update(true) end)
end

-- ------------------------------------------------------------------ reminders
-- Leadership sends one short message; every guildmate's addon works out for itself whether it applies (not attuned yet) and
-- shows a banner on screen, out of combat only (held until the fight is over).
local lastRemind, shownAt, waiting = {}, {}, nil

local function cleanNote(s)
    s = string.gsub(tostring(s or ""), "[%c|]", "")
    return string.sub(s, 1, 100)
end

-- returns ok, number of reporting guildmates who are not attuned (who will most likely see it)
function A.Remind(key, note)
    if not A.CanLead() then ns.Print("Only guild ranks 0 and 1 can send attunement reminders.") return false end
    if not (IsInGuild and IsInGuild()) then ns.Print("You are not in a guild.") return false end
    local def = A.Def(key)
    if not def then return false end
    local t = (GetTime and GetTime()) or 0
    if lastRemind[key] and t - lastRemind[key] < 300 then ns.Print("A reminder for this attunement went out a moment ago. Please wait 5 minutes.") return false end
    if C_ChatInfo and C_ChatInfo.InChatMessagingLockdown and C_ChatInfo.InChatMessagingLockdown() then
        ns.Print("Addon messages are locked right now (a fight is in progress).") return false
    end
    if not ns.SendPayload("a", key .. ";" .. ns.Esc(cleanNote(note)), "GUILD", nil, true) then return false end
    lastRemind[key] = t
    local pending = 0
    for _, r in ipairs(A.Rows(key)) do if r.rec.state ~= "D" then pending = pending + 1 end end
    return true, pending
end

local banner
local PAD, BANNER_W = 16, 478

-- one objective per line: green when it is complete, white while it is open
local function objectiveLine(text)
    local have, need = string.match(text, "(%d+)/(%d+)")
    local done = have and need and tonumber(need) > 0 and tonumber(have) >= tonumber(need)
    return (done and "|cff4cd964- " or "|cffffffff- ") .. text .. "|r"
end

-- what the banner shows: { name, headline, step, progress, objectives = { text, ... }, note, noteFrom }
function A.BuildInfo(def, rec, sender, note)
    local info = { name = def.name, objectives = {} }
    if sender then
        info.headline = string.format("%s reminds you to finish the %s attunement.", sender, def.name)
    else
        info.headline = string.format("Time to finish the %s attunement.", def.name)
    end
    if rec.state == "D" then
        info.step = "You are attuned. Nothing left to do."
    elseif rec.state == "N" then
        info.step = "Not started. First quest: " .. (rec.q or "?")
    else
        info.step = string.format("Step %d of %d: %s", rec.step, rec.total, rec.q or "?")
        if rec.state == "P" then info.progress = "Not picked up yet" end
    end
    local d = rec.d or ""
    local prog, rest = string.match(d, "^(%d+/%d+) done%.?%s*(.*)$")
    if prog then info.progress = prog .. " quests done" d = rest end
    for part in string.gmatch(d .. " / ", "(.-) / ") do
        if part ~= "" then info.objectives[#info.objectives + 1] = part end
    end
    if note and note ~= "" then info.note, info.noteFrom = note, sender end
    return info
end

-- stacks the text blocks top to bottom (each one measured, so nothing can overlap) and puts Dismiss under the last one
local function layoutBanner(p, info)
    local y = 50
    local function block(fs, text, gap)
        if not text or text == "" then fs:Hide() return end
        fs:SetText(text)
        fs:ClearAllPoints()
        fs:SetPoint("TOPLEFT", p, "TOPLEFT", PAD, -y)
        fs:Show()
        local h = fs:GetStringHeight()
        if not h or h < 1 then h = 14 end
        y = y + h + gap
    end
    block(p.head, info.headline, 8)
    block(p.step, info.step, 4)
    block(p.prog, info.progress, 8)
    local lines = {}
    for _, o in ipairs(info.objectives) do lines[#lines + 1] = objectiveLine(o) end
    block(p.objs, table.concat(lines, "\n"), 10)
    local note
    if info.note then
        note = "|cff8c919c" .. (info.noteFrom and ("Note from " .. info.noteFrom) or "Note") .. "|r\n|cffffd24a" .. info.note .. "|r"
    end
    block(p.note, note, 10)
    p.dismiss:ClearAllPoints()
    p.dismiss:SetPoint("TOPLEFT", p, "TOPLEFT", PAD, -(y + 2))
    p:SetHeight(y + 2 + 30 + 16)
end

local function showBanner(info)
    local W = ns.W
    if not (W and CreateFrame and UIParent) then return end
    local C = W.C
    if not banner then
        local p = W.Box(UIParent, C.card, C.border, "YessirRaidToolsAttuneReminder")
        p:SetSize(BANNER_W, 200)
        p:SetPoint("TOP", UIParent, "TOP", 0, -140)
        p:SetFrameStrata("FULLSCREEN_DIALOG")
        p:EnableMouse(true)
        p.title = W.Text(p, 15, C.text)
        p.title:SetPoint("TOPLEFT", PAD, -14)
        p.line = W.Rect(p, "ARTWORK", { C.border[1], C.border[2], C.border[3], 0.9 })
        p.line:SetPoint("TOPLEFT", PAD, -38)
        p.line:SetPoint("TOPRIGHT", -PAD, -38)
        p.line:SetHeight(1)
        local function seg(size, color)
            local fs = W.Text(p, size, color)
            fs:SetWidth(BANNER_W - 2 * PAD)
            fs:SetJustifyV("TOP")
            fs:SetSpacing(2)
            return fs
        end
        p.head = seg(12, C.text)
        p.step = seg(13, { 1, 0.82, 0.2, 1 })
        p.prog = seg(11, C.dim)
        p.objs = seg(12, C.text)
        p.note = seg(12, C.text)
        p.dismiss = W.Button(p, "Dismiss", 120, function() p:Hide() end, true)
        p:Hide()
        banner = p
    end
    banner.title:SetText("Attunement reminder: " .. info.name)
    layoutBanner(banner, info)
    local stamp = (GetTime and GetTime()) or 0
    banner.shownAt = stamp
    banner:Show()
    if C_Timer and C_Timer.After then
        C_Timer.After(0.05, function() if banner and banner.shownAt == stamp then layoutBanner(banner, info) end end)   -- measure again once drawn
        C_Timer.After(60, function() if banner and banner.shownAt == stamp then banner:Hide() end end)
    end
end

local function inFight()
    if InCombatLockdown and InCombatLockdown() then return true end
    if UnitAffectingCombat and UnitAffectingCombat("player") then return true end
    if IsEncounterInProgress and IsEncounterInProgress() then return true end
    return false
end

local function deliver(info)
    if inFight() then waiting = info return false end
    waiting = nil
    showBanner(info)
    return true
end

function A.OnRemind(sender, key, note)
    local def = A.Def(key)
    if not def or not A.IsChecked() or not A.SenderOk(sender) then return false end
    local t = (GetTime and GetTime()) or 0
    if shownAt[key] and t - shownAt[key] < 600 then return false end
    local recs, fac = A.ScanMine()
    local rec = recs[key]
    if not rec or rec.state == "D" then return false end
    shownAt[key] = t
    return deliver(A.BuildInfo(def, rec, sender, note))
end

ns.OnPayload.a = function(sender, channel, payload)
    if channel ~= "GUILD" then return end
    local key, note = string.match(payload or "", "^([^;]*);?(.*)$")
    if not key then return end
    A.OnRemind(sender, key, cleanNote(ns.Unesc(note or "")))
end

-- remind yourself, any time: shows the banner for your own progress (no rank, wait time or fight rules; it is your own command)
function A.RemindMe(key, note)
    local def = (key and A.Def(key)) or A.DEFS[1]
    local recs = A.ScanMine()
    local rec = recs[def.key]
    if not rec then
        ns.Print(string.format("%s: nothing to show. It needs level %d and a known faction (you are level %d).", def.name, def.minLevel or 0, myLevel()))
        return false
    end
    showBanner(A.BuildInfo(def, rec, nil, cleanNote(note)))
    return true
end

-- a sample banner with made-up progress, to look at the layout
function A.TestReminder()
    local def = A.DEFS[1]
    local rec = { step = 1, total = 11, state = "L", q = "Warlord's Command",
        d = "0/1 Overlord Wyrmthalak slain / 0/1 Highlord Omokk slain / 1/1 War Master Voone slain / 0/1 Important Blackrock Documents" }
    showBanner(A.BuildInfo(def, rec, "Test", "Example note from leadership"))
end

-- /yrt attune me: how the chain reads for this character (to check the quest IDs in game)
function A.PrintMine()
    local fac = myFaction()
    if not fac then ns.Print("Attunements: could not read your faction.") return end
    for _, def in ipairs(A.DEFS) do
        local chain = def.chains[fac]
        if chain and myLevel() < (def.minLevel or 0) then
            ns.Print(string.format("%s: not reported, it needs level %d (you are %d).", def.name, def.minLevel, myLevel()))
        elseif chain then
            local rec = A.ScanChain(def, chain)
            ns.Print(string.format("%s (%s): step %d/%d, %s. %s%s", def.name, fac, rec.step, rec.total,
                ({ D = "attuned", L = "in your quest log", P = "next quest not picked up", N = "not started" })[rec.state] or rec.state,
                rec.q or "", (rec.d and rec.d ~= "") and (" - " .. rec.d) or ""))
            local line = {}
            for i, st in ipairs(chain) do
                local n = 0
                for _, qd in ipairs(st.quests) do if completed(qd[1]) then n = n + 1 end end
                line[#line + 1] = i .. (((st.any and n > 0) or n == #st.quests) and "=done" or (n > 0 and ("=" .. n .. "/" .. #st.quests) or (inLog(st.quests[1][1]) and "=log" or "=-")))
            end
            ns.Print("  " .. table.concat(line, " "))
        end
    end
end

-- ------------------------------------------------------------------ events
local ev = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "QUEST_ACCEPTED", "QUEST_REMOVED", "QUEST_TURNED_IN", "QUEST_LOG_UPDATE", "PLAYER_REGEN_ENABLED" }) do
    pcall(ev.RegisterEvent, ev, e)
end
local queued, ticking = false, false
ev:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_ENTERING_WORLD" then
        after(15, function() A.Update(true) end)
        if not ticking then
            ticking = true
            local function tick() A.Update(true) after(1800, tick) end
            after(1800, tick)
        end
    elseif event == "PLAYER_REGEN_ENABLED" then
        if pending then after(5, function() A.Update(false) end) end
        if waiting then after(3, function() if waiting then deliver(waiting) end end) end
    elseif not queued then
        queued = true
        after(20, function() queued = false A.Update(false) end)
    end
end)
