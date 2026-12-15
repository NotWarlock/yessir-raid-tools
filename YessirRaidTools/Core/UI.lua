-- UI.lua: the Yessir Raid Tools window. A flat dark panel with a sidebar; pages register
-- themselves with ns.RegisterPage so other files (Invites, Notes, Visual Notes) can add pages.
local addonName, ns = ...
local W = ns.W
local C = W.C

local FRAME_W, FRAME_H, SIDE_W = 960, 700, 168
local PAGE_W = FRAME_W - SIDE_W - 32
local BODY_H = FRAME_H - 68 - 14
ns.PAGE_W, ns.BODY_H = PAGE_W, BODY_H

local frame, pageFrames, navButtons = nil, {}, {}
local current
local relayoutSidebar, leadState
local LEADER_PAGES = { specs = true, attune = true, dongbonus = true, lootmaster = true }   -- the Leadership group: guild rank 0 and 1 only
local headerTitle, headerSub
local plan, imp, exp, set = {}, {}, {}, {}
ns.ui = { plan = plan, imp = imp, exp = exp, set = set }   -- exposed for tests and debugging

-- ------------------------------------------------------------------ page registry
ns.pageDefs = ns.pageDefs or {}
function ns.RegisterPage(def)
    for i, d in ipairs(ns.pageDefs) do
        if d.key == def.key then ns.pageDefs[i] = def return end
    end
    table.insert(ns.pageDefs, def)
    table.sort(ns.pageDefs, function(a, b) return (a.order or 50) < (b.order or 50) end)
end

local function defOf(key)
    for _, d in ipairs(ns.pageDefs) do if d.key == key then return d end end
end

function ns.CurrentPage() return current end

-- Repaint the visible page (called on roster changes and after actions).
function ns.RefreshUI()
    if not frame or not frame:IsShown() then return end
    local def = defOf(current)
    if def and def.refresh then def.refresh() end
end

-- ------------------------------------------------------------------ plan page
local ROLE_COLOR = { T = "|cff4fa3ff", H = "|cff4fff7a", M = "|cffff8844", R = "|cffc9a0ff", ["?"] = "|cff999999" }
local ROLE_SHORT = { T = "Tank", H = "Heal", M = "Melee", R = "Ranged", ["?"] = "?" }
local STATE_TEXT = { ok = "|cff40d973ok|r", missing = "|cfff25252absent|r", offline = "|cff8c919coffline|r" }
local STATE_DOT = { ok = C.good, move = C.warn, missing = C.bad, offline = C.off }

local function buildPlan(page)
    local cardW = math.floor((PAGE_W - 12) / 2)
    plan.content = W.ScrollArea(page, PAGE_W, BODY_H)
    plan.content:SetPoint("TOPLEFT", 0, 0)
    local c = plan.content.content

    plan.prev = W.Button(c, "<", 28, function() ns.SelectRaid((ns.raidIndex or 1) - 1) end)
    plan.prev:SetPoint("TOPLEFT", 0, 0)
    plan.raidText = W.Text(c, 14, C.text)
    plan.raidText:SetPoint("LEFT", plan.prev, "RIGHT", 10, 0)
    plan.next = W.Button(c, ">", 28, function() ns.SelectRaid((ns.raidIndex or 1) + 1) end)
    plan.next:SetPoint("TOPLEFT", 200, 0)

    plan.apply = W.Button(c, "Apply groups", 112, function() ns.ApplyGroups(ns.raidIndex) end, true)
    plan.apply:SetPoint("TOPRIGHT", 0, 0)
    plan.invite = W.Button(c, "Invite missing", 112, function() ns.InviteMissing(ns.raidIndex) end)
    plan.invite:SetPoint("RIGHT", plan.apply, "LEFT", -8, 0)
    plan.moves = W.Button(c, "Print moves", 100, function() ns.PrintMoves(ns.raidIndex) end)
    plan.moves:SetPoint("RIGHT", plan.invite, "LEFT", -8, 0)

    plan.chips = W.Text(c, 11, C.dim)
    plan.chips:SetPoint("TOPLEFT", 0, -40)

    plan.boxes = {}
    for g = 1, 8 do
        local col, row = (g - 1) % 2, math.floor((g - 1) / 2)
        local card = W.Box(c, C.card, C.border)
        card:SetSize(cardW, 108)
        card:SetPoint("TOPLEFT", col * (cardW + 12), -66 - row * 116)
        local box = { card = card, rows = {} }
        box.header = W.Text(card, 10, C.dim)
        box.header:SetPoint("TOPLEFT", 12, -9)
        box.count = W.Text(card, 10, C.dim)
        box.count:SetPoint("TOPRIGHT", -12, -9)
        box.count:SetJustifyH("RIGHT")
        box.line = W.Rect(card, "ARTWORK", C.border)
        box.line:SetPoint("TOPLEFT", 1, -24)
        box.line:SetPoint("TOPRIGHT", -1, -24)
        box.line:SetHeight(1)
        for s = 1, 5 do
            local r = {}
            r.dot = W.Rect(card, "ARTWORK", C.off)
            r.dot:SetSize(6, 6)
            r.dot:SetPoint("TOPLEFT", 12, -36 - (s - 1) * 14)
            r.name = W.Text(card, 12, C.text)
            r.name:SetPoint("TOPLEFT", 26, -31 - (s - 1) * 14)
            r.meta = W.Text(card, 10, C.dim)
            r.meta:SetPoint("TOPLEFT", 150, -33 - (s - 1) * 14)
            r.stat = W.Text(card, 10, C.dim)
            r.stat:SetPoint("TOPRIGHT", -12, -33 - (s - 1) * 14)
            r.stat:SetJustifyH("RIGHT")
            box.rows[s] = r
        end
        plan.boxes[g] = box
    end
    plan.footer = W.Text(c, 11, C.dim)
    plan.footer:SetPoint("TOPLEFT", 0, -534)

    -- your group: every player in the selected raid with an editable name
    local CW = PAGE_W - 12
    plan.group = W.Card(c, "Your group", CW, 300)
    plan.group:SetPoint("TOPLEFT", 0, -556)
    plan.groupHelp = W.Text(plan.group, 10, C.dim)
    plan.groupHelp:SetPoint("TOPLEFT", 14, -30)
    plan.groupHelp:SetWidth(CW - 28)
    plan.groupHelp:SetText("Everyone in this raid. Edit a name to match the character in game, then press Enter. Renames are kept until you import a new plan.")
    plan.cells = {}
    local colW = math.floor((CW - 28 - 16) / 2)
    for i = 1, 40 do
        local col, row = (i - 1) % 2, math.floor((i - 1) / 2)
        local x, y = 14 + col * (colW + 16), -56 - row * 30
        local cell = {}
        cell.dot = W.Rect(plan.group, "ARTWORK", C.off)
        cell.dot:SetSize(6, 6)
        cell.dot:SetPoint("TOPLEFT", x, y - 10)
        cell.input = W.Input(plan.group, 150)
        cell.input:SetPoint("TOPLEFT", x + 12, y)
        cell.meta = W.Text(plan.group, 10, C.dim)
        cell.meta:SetPoint("TOPLEFT", x + 172, y - 4)
        cell.stat = W.Text(plan.group, 10, C.dim)
        cell.stat:SetPoint("TOPRIGHT", plan.group, "TOPLEFT", x + colW, y - 4)
        cell.stat:SetJustifyH("RIGHT")
        local eb = cell.input.edit
        local function commit()
            local m = cell.member
            if not m then return end
            local ok, err = ns.RenamePlayer(m.key, eb:GetText())
            if not ok then ns.Print(err) end
            eb:SetText(m.name)
            if ok then ns.RefreshUI() end
        end
        cell.commit = commit
        eb:SetScript("OnEnterPressed", function(self) commit() self:ClearFocus() end)
        eb:SetScript("OnEditFocusLost", function()
            if cell.input.SetBackdropBorderColor then cell.input:SetBackdropBorderColor(C.border[1], C.border[2], C.border[3], 1) end
            commit()
        end)
        plan.cells[i] = cell
    end
    plan.outside = W.Text(plan.group, 11, C.dim)
    plan.outside:SetWidth(CW - 28)
    plan.outside:SetJustifyV("TOP")

    plan.empty = CreateFrame("Frame", nil, page)
    plan.empty:SetAllPoints()
    local card = W.Card(plan.empty, "No plan loaded", PAGE_W, 150)
    card:SetPoint("TOPLEFT", 0, 0)
    local msg = W.Text(card, 12, C.text)
    msg:SetPoint("TOPLEFT", 14, -40)
    msg:SetWidth(PAGE_W - 28)
    msg:SetText("Build raids in the Google Sheet, use WoW Forever > Export raids for addon, then paste the string on the Import page.")
    local go = W.Button(card, "Open Import", 120, function() ns.ShowUI("import") end, true)
    go:SetPoint("BOTTOMLEFT", 14, 16)
end

local function refreshPlan()
    if not ns.plan then
        plan.content:Hide()
        plan.empty:Show()
        return
    end
    plan.empty:Hide()
    plan.content:Show()
    local p, idx = ns.plan, ns.raidIndex or 1
    local raid = p.raids[idx]
    local status, counts = ns.BuildStatus(raid, ns.ReadGroup())
    local r, g, b = W.Accent()
    local accentHex = string.format("|cff%02x%02x%02x", math.floor(r * 255 + 0.5), math.floor(g * 255 + 0.5), math.floor(b * 255 + 0.5))
    plan.raidText:SetText(string.format("Raid %d of %d%s", idx, #p.raids, raid.day and ("   " .. accentHex .. raid.day .. "|r") or ""))
    plan.next:ClearAllPoints()
    plan.next:SetPoint("TOPLEFT", 150 + (raid.day and string.len(raid.day) * 7 or 0), 0)
    plan.chips:SetText(string.format("|cff40d973%d|r in place     |cffffbf33%d|r to move     |cfff25252%d|r absent     |cff8c919c%d|r offline     %d-man plan, %d players",
        counts.ok, counts.move, counts.missing, counts.offline, p.size, raid.count))
    for gi = 1, 8 do
        local party, box = raid.parties[gi], plan.boxes[gi]
        if party then
            box.card:Show()
            box.header:SetText("GROUP " .. gi)
            box.count:SetText(#party .. "/5")
            for s = 1, 5 do
                local row, entry = box.rows[s], status[gi][s]
                if entry then
                    local m = entry.m
                    local cc = RAID_CLASS_COLORS and RAID_CLASS_COLORS[m.class]
                    if cc then row.name:SetTextColor(cc.r, cc.g, cc.b, 1) else row.name:SetTextColor(1, 1, 1, 1) end
                    row.name:SetText(m.name)
                    row.meta:SetText((ROLE_COLOR[m.role] or "") .. (ROLE_SHORT[m.role] or "?") .. "|r  " .. m.spec)
                    local dc = STATE_DOT[entry.state]
                    row.dot:SetColorTexture(dc[1], dc[2], dc[3], 1)
                    row.dot:Show()
                    row.stat:SetText(entry.state == "move" and ("|cffffbf33in G" .. tostring(entry.cur) .. "|r") or STATE_TEXT[entry.state])
                else
                    row.name:SetText("")
                    row.meta:SetText("")
                    row.stat:SetText("")
                    row.dot:Hide()
                end
            end
        else
            box.card:Hide()
        end
    end
    if #p.bench > 0 then
        plan.footer:SetText(#p.bench .. " available players were not placed. Type /yrt bench to list them.")
    else
        plan.footer:SetText("")
    end

    -- group list
    local flat = {}
    for gi, party in ipairs(raid.parties) do
        for si, m in ipairs(party) do flat[#flat + 1] = { m = m, entry = status[gi][si], gi = gi } end
    end
    local inGroup = ns.ReadGroup()
    for i = 1, 40 do
        local cell, it = plan.cells[i], flat[i]
        if it then
            local m, e = it.m, it.entry
            cell.member = m
            cell.dot:Show() cell.input:Show() cell.meta:Show() cell.stat:Show()
            local dc = STATE_DOT[e.state]
            cell.dot:SetColorTexture(dc[1], dc[2], dc[3], 1)
            local eb = cell.input.edit
            if not (eb.HasFocus and eb:HasFocus()) then eb:SetText(m.name) end
            -- a renamed player is not who the plan meant: use the class of the character really in the group, else grey
            local cls = m.class
            if m.orig then
                cls = nil
                for _, g in ipairs(inGroup) do if g.name == m.key then cls = g.class break end end
            end
            local cc = cls and RAID_CLASS_COLORS and RAID_CLASS_COLORS[cls]
            if cc then eb:SetTextColor(cc.r, cc.g, cc.b, 1) else eb:SetTextColor(0.62, 0.64, 0.68, 1) end
            cell.meta:SetText((ROLE_COLOR[m.role] or "") .. (ROLE_SHORT[m.role] or "?") .. "|r")
            cell.stat:SetText(e.state == "move" and ("|cffffbf33in G" .. tostring(e.cur) .. " > G" .. it.gi .. "|r")
                or (e.state == "ok" and ("|cff40d973G" .. it.gi .. "|r") or STATE_TEXT[e.state]))
        else
            cell.member = nil
            cell.dot:Hide() cell.input:Hide() cell.meta:Hide() cell.stat:Hide()
        end
    end
    local rows = math.ceil(#flat / 2)
    local known = {}
    for _, rd in ipairs(p.raids) do
        for _, party in ipairs(rd.parties) do for _, m in ipairs(party) do known[m.key] = true end end
    end
    for _, m in ipairs(p.bench) do known[m.key] = true end
    local extra = {}
    for _, c in ipairs(ns.ReadGroup()) do
        if not known[c.name] then
            local cc = c.class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[c.class]
            local hex = cc and string.format("|cff%02x%02x%02x", math.floor(cc.r * 255 + 0.5), math.floor(cc.g * 255 + 0.5), math.floor(cc.b * 255 + 0.5)) or "|cffffffff"
            extra[#extra + 1] = hex .. c.display .. "|r"
        end
    end
    plan.outside:ClearAllPoints()
    plan.outside:SetPoint("TOPLEFT", 14, -56 - rows * 30 - 6)
    if #extra > 0 then
        plan.outside:SetText("In your group but not in the plan: " .. table.concat(extra, ", ") .. ".  Rename the absent plan player to match to fix it.")
    else
        plan.outside:SetText("Everyone in your group is in the plan.")
    end
    local cardH = 56 + rows * 30 + 6 + (#extra > 0 and 44 or 24)
    plan.group:SetHeight(cardH)
    plan.content:SetContentHeight(556 + cardH + 10)
end

-- ------------------------------------------------------------------ import page
local function buildImport(page)
    local card = W.Card(page, "Plan string", PAGE_W, 470)
    card:SetPoint("TOPLEFT", 0, 0)
    local help = W.Text(card, 11, C.dim)
    help:SetPoint("TOPLEFT", 14, -34)
    help:SetWidth(PAGE_W - 28)
    help:SetText("In the sheet use WoW Forever > Export raids for addon, click a cell in the Addon Export tab, copy it and paste below. Plans survive reloads.")
    imp.box = W.ScrollEdit(card, PAGE_W - 28, 340)
    imp.box:SetPoint("TOPLEFT", 14, -62)
    imp.status = W.Text(card, 11, C.dim)
    local load = W.Button(card, "Load plan", 110, function()
        local text = imp.box.edit:GetText()
        local parsed, err = ns.ParsePlan(text)
        if parsed then
            imp.status:SetText("|cff40d973Loaded " .. #parsed.raids .. " raid(s), " .. parsed.total .. " players.|r")
            ns.SetPlan(parsed, text)
        else
            imp.status:SetText("|cfff25252" .. tostring(err) .. "|r")
        end
    end, true)
    load:SetPoint("BOTTOMLEFT", 14, 16)
    local clear = W.Button(card, "Clear", 80, function()
        imp.box.edit:SetText("")
        imp.status:SetText("")
    end)
    clear:SetPoint("LEFT", load, "RIGHT", 8, 0)
    imp.status:SetPoint("LEFT", clear, "RIGHT", 14, 0)
end

-- ------------------------------------------------------------------ export page
local function buildExport(page)
    local card = W.Card(page, "Roster export", PAGE_W, 470)
    card:SetPoint("TOPLEFT", 0, 0)
    local help = W.Text(card, 11, C.dim)
    help:SetPoint("TOPLEFT", 14, -34)
    help:SetWidth(PAGE_W - 28)
    help:SetText("Pick a source, click the box, press Ctrl+A then Ctrl+C, and paste into the sheet's Roster tab at A2. Name goes in Character (A) and \"Class - Spec\" in Main Build (B). Only your own spec is known to the game; fill the others in the sheet.")
    local lbl = W.Text(card, 12, C.text)
    lbl:SetPoint("TOPLEFT", 14, -78)
    lbl:SetText("Minimum level")
    exp.level = W.Input(card, 56, true)
    exp.level:SetPoint("LEFT", lbl, "RIGHT", 12, 0)
    exp.level.edit:SetMaxLetters(2)
    exp.level.edit:SetText("1")
    local function minLevel()
        local v = tonumber(exp.level.edit:GetText()) or 1
        if ns.db then ns.db.minLevel = v end
        return v
    end
    local function show(text, extra)
        if not text then
            exp.box.edit:SetText("")
            exp.status:SetText("|cfff25252" .. tostring(extra) .. "|r")
            return
        end
        exp.box.edit:SetText(text)
        exp.status:SetText(tostring(extra) .. " character(s)")
        exp.box.edit:SetFocus()
        exp.box.edit:HighlightText()
    end
    local guild = W.Button(card, "Guild roster", 110, function()
        exp.status:SetText("Requesting guild roster...")
        ns.ExportGuild(minLevel(), show)
    end, true)
    guild:SetPoint("LEFT", exp.level, "RIGHT", 24, 0)
    local grp = W.Button(card, "Current group", 110, function()
        local text, n = ns.ExportRaid(minLevel())
        show(text, n)
    end)
    grp:SetPoint("LEFT", guild, "RIGHT", 8, 0)
    exp.status = W.Text(card, 11, C.dim)
    exp.status:SetPoint("LEFT", grp, "RIGHT", 14, 0)
    exp.box = W.ScrollEdit(card, PAGE_W - 28, 340)
    exp.box:SetPoint("TOPLEFT", 14, -112)
    ns.SetExportLevel = function(v) exp.level.edit:SetText(tostring(v)) end
end

-- ------------------------------------------------------------------ settings page
local function buildSettings(page)
    -- one tab per section, each with its own scrolling area
    local TABS = {
        { key = "log",   label = "Combat log" },
        { key = "notes", label = "Notes and sharing" },
        { key = "pin",   label = "Pinned windows" },
        { key = "look",  label = "Appearance" },
        { key = "sound", label = "Sound" },
    }
    set.areas = {}
    for _, t in ipairs(TABS) do
        local a = W.ScrollArea(page, PAGE_W, BODY_H - 44)
        a:SetPoint("TOPLEFT", 0, -44)
        a:Hide()
        set.areas[t.key] = a
    end
    local function showTab(key)
        for k, a in pairs(set.areas) do if k == key then a:Show() else a:Hide() end end
        if ns.db then ns.db.settingsTab = key end
    end
    set.tabs = W.Segmented(page, 600, TABS,
        function() return ns.db and ns.db.settingsTab or "log" end,
        function(k) showTab(k) end)
    set.tabs:SetPoint("TOPLEFT", 0, 0)
    set.showTab = showTab
    local CW = PAGE_W - 12
    local inner = CW - 28
    local content = set.areas.log.content

    -- combat log
    local log = W.Card(content, "Combat log", CW, 268)
    log:SetPoint("TOPLEFT", 0, 0)
    set.dot = W.Rect(log, "ARTWORK", C.off)
    set.dot:SetSize(8, 8)
    set.dot:SetPoint("TOPLEFT", 14, -41)
    set.state = W.Text(log, 12, C.text)
    set.state:SetPoint("LEFT", set.dot, "RIGHT", 8, 0)
    set.now = W.Button(log, "Toggle now", 110, function() ns.ToggleLogging() end)
    set.now:SetPoint("TOPRIGHT", -14, -32)
    local toggles = {
        { "logRaids",    "Start the combat log when I enter a raid", "Turns logging on automatically in any raid instance." },
        { "logDungeons", "Also start it in 5-player dungeons",       "Same behaviour for dungeons." },
        { "logStop",     "Stop logging when I leave",                "Only if Yessir Raid Tools started it. A log you started yourself stays on." },
        { "logNotify",   "Show a chat message when logging changes", "A short line such as: Combat log ON in <instance>." },
    }
    set.toggles = {}
    for i, t in ipairs(toggles) do
        local key = t[1]
        local row = W.Toggle(log, t[2], t[3], inner,
            function() return ns.db and ns.db[key] end,
            function(v)
                if ns.db then ns.db[key] = v and true or false end
                ns.ApplyLogSettings()
            end)
        row:SetPoint("TOPLEFT", 14, -68 - (i - 1) * 46)
        set.toggles[i] = row
    end

    set.areas.log:SetContentHeight(280)

    -- sound: one place for the channel every YRT sound plays on, plus the main sound switches
    local snd = W.Card(set.areas.sound.content, "Sound", CW, 420)
    snd:SetPoint("TOPLEFT", 0, 0)
    local sh = W.Text(snd, 10, C.dim)
    sh:SetPoint("TOPLEFT", 14, -32)
    sh:SetWidth(inner)
    sh:SetText("Controls every sound the addon plays: death sound, countdown voice and the meme sounds. The addon never changes your game volume. Master ignores your Sound Effects and Music sliders; the other channels follow them.")
    set.sndAll = W.Toggle(snd, "Play YRT sounds", "The master switch. Off silences everything below (the Test buttons still play).", inner,
        function() return ns.SoundsOn() end, function(v) if ns.db then ns.db.soundsOn = v and true or false end end)
    set.sndAll:SetPoint("TOPLEFT", 14, -76)
    local cl = W.Text(snd, 12, C.text)
    cl:SetPoint("TOPLEFT", 14, -134)
    cl:SetText("Sound channel")
    set.chan = W.Dropdown(snd, 230, function() return ns.SoundChannelLabel(ns.SoundChannel()) end, function()
        local items = {}
        for _, c in ipairs(ns.SOUND_CHANNELS) do items[#items + 1] = { key = c.key, label = c.label } end
        return { items = items, onPick = function(it)
            if ns.db then ns.db.soundChannel = it.key end
            set.chan:Refresh()
            if ns.Deaths then ns.Deaths.PlaySound(true) end
        end }
    end)
    set.chan:SetPoint("TOPLEFT", 130, -130)
    set.chanTest = W.Button(snd, "Play test sound", 140, function() if ns.Deaths then ns.Deaths.PlaySound(true) end end)
    set.chanTest:SetPoint("LEFT", set.chan, "RIGHT", 8, 0)
    set.sndDeath = W.Toggle(snd, "Death sound", "Plays \"oh no\" on every guild death (Meme > Guild deaths has the rest).", inner,
        function() return ns.Deaths and ns.Deaths.SoundOn() end, function(v) if ns.db then ns.db.deathSound = v and true or false end end)
    set.sndDeath:SetPoint("TOPLEFT", 14, -174)
    local lv = W.Text(snd, 12, C.text)
    lv:SetPoint("TOPLEFT", 14, -232)
    lv:SetText("Sound level")
    set.sndLevel = W.Dropdown(snd, 230, function() return ns.Deaths and ns.Deaths.SoundLabel(ns.Deaths.SoundKey()) or "" end, function()
        local items = {}
        for _, c in ipairs(ns.Deaths and ns.Deaths.SOUNDS or {}) do items[#items + 1] = { key = c.key, label = c.label } end
        return { items = items, onPick = function(it)
            if ns.db then ns.db.deathSoundFile = it.key end
            set.sndLevel:Refresh()
            ns.Deaths.PlaySound(true)
        end }
    end)
    set.sndLevel:SetPoint("TOPLEFT", 130, -228)
    set.sndVoice = W.Toggle(snd, "Voice countdown", "Says 5, 4, 3, 2, 1 out loud for pulls and breaks (Timers has the voice choice).", inner,
        function() return ns.Timers and ns.Timers.VoiceOn() end, function(v) if ns.db then ns.db.timerVoice = v and true or false end end)
    set.sndVoice:SetPoint("TOPLEFT", 14, -272)
    set.sndMeme = W.Toggle(snd, "Meme popup sounds", "The sound that plays with the meme popups.", inner,
        function() return ns.Meme and ns.Meme.SoundOn() end, function(v) if ns.db then ns.db.meme67Sound = v and true or false end end)
    set.sndMeme:SetPoint("TOPLEFT", 14, -318)
    set.sndWipe = W.Toggle(snd, "Silent in raids", "Any death while you are in a raid group, inside a raid instance (trash included) or in a boss encounter mutes the death sound, the chat line and the roast or condolence. Deaths are still counted.", inner,
        function() return ns.Deaths and ns.Deaths.WipeSilenceOn() end, function(v) if ns.db then ns.db.deathWipeSilence = v and true or false end end)
    set.sndWipe:SetPoint("TOPLEFT", 14, -364)
    set.areas.sound:SetContentHeight(420 + 8)

    -- notes and sharing: one row per kind of sender, each with its own rules
    local TIERS = {
        { "leader",     "Leaders and assistants", "Group leader or assistant in my party or raid" },
        { "group",      "My group",               "Everyone else in my party or raid" },
        { "groupguild", "Group and guild",        "Sent on the guild channel" },
        { "anyone",     "Anyone",                 "Everybody else" },
    }
    local COLX = { 400, 500, 600 }
    local notes = W.Card(set.areas.notes.content, "Notes and shared maps", CW, 66 + #TIERS * 50 + 96)
    notes:SetPoint("TOPLEFT", 0, 0)
    set.areas.notes:SetContentHeight(66 + #TIERS * 50 + 108)
    local lbl = W.Text(notes, 10, C.dim)
    lbl:SetPoint("TOPLEFT", 14, -32)
    lbl:SetWidth(inner)
    lbl:SetText("Each kind of sender has its own rules for notes and maps they send you. A sender is placed in the first row that fits.")
    for i, name in ipairs({ "Accept", "Open page", "Pin on screen" }) do
        local h = W.Text(notes, 10, C.dim)
        h:SetPoint("TOPLEFT", COLX[i] - 20, -56)
        h:SetWidth(76)
        h:SetJustifyH("CENTER")
        h:SetText(name)
    end
    set.ruleRows = {}
    for r, t in ipairs(TIERS) do
        local tier = t[1]
        local y = -76 - (r - 1) * 50
        local name = W.Text(notes, 12, C.text)
        name:SetPoint("TOPLEFT", 14, y - 2)
        name:SetText(t[2])
        local sub = W.Text(notes, 10, C.dim)
        sub:SetPoint("TOPLEFT", 14, y - 20)
        sub:SetText(t[3])
        local row = { }
        for c, field in ipairs({ "accept", "open", "pin" }) do
            local tg = W.Toggle(notes, "", "", 36,
                function() return ns.NoteRule(tier)[field] end,
                function(v) ns.NoteRule(tier)[field] = v and true or false end)
            tg:SetHeight(20)
            tg.desc:Hide()
            tg:SetPoint("TOPLEFT", COLX[c], y - 2)
            row[field] = tg
        end
        set.ruleRows[tier] = row
    end
    set.noteToggles = {}
    set.noteToggles[1] = W.Toggle(notes, "Popup for new visual notes", "In a raid, a popup tells you when the leader or an assistant sends a visual note, with View and Dismiss.", inner,
        function() return not (ns.db and ns.db.visualPopup == false) end, function(v) if ns.db then ns.db.visualPopup = v and true or false end end)
    set.noteToggles[1]:SetPoint("TOPLEFT", 14, -76 - #TIERS * 50 - 4)

    -- pinned note (mirrors the usual raid-note settings)
    local pin = W.Card(set.areas.pin.content, "Pinned note and map windows", CW, 598)
    pin:SetPoint("TOPLEFT", 0, 0)
    set.areas.pin:SetContentHeight(610)
    local function dbToggle(key, label, desc, y)
        local row = W.Toggle(pin, label, desc, inner,
            function() return ns.db and ns.db[key] end,
            function(v)
                if ns.db then ns.db[key] = v and true or false end
                if ns.RefreshOverlay then ns.RefreshOverlay() end
                if ns.UpdateOverlayVisibility then ns.UpdateOverlayVisibility() end
            end)
        row:SetPoint("TOPLEFT", 14, y)
        set.pinToggles[#set.pinToggles + 1] = row
    end
    set.pinToggles = {}
    dbToggle("noteHideSolo",   "Hide outside a party or raid", "The pinned note disappears while you are not grouped.", -34)
    dbToggle("noteRaidOnly",   "Show only inside a raid instance", "Hidden in cities, dungeons and the open world.", -76)
    dbToggle("noteHideCombat", "Hide during combat", "Comes back when combat ends.", -118)
    dbToggle("noteLocked",     "Lock the text note", "Stops the pinned text note being dragged or resized. Also on the note itself (Lock button).", -160)
    dbToggle("visLocked",      "Lock the visual note", "Stops the pinned visual note being dragged or resized. Separate from the text note.", -202)
    dbToggle("noteOutline",    "Font with outline", "Easier to read over busy backgrounds.", -244)
    local function dbSlider(key, label, lo, hi, step, def, y, fmt)
        local row = W.Slider(pin, label, inner, lo, hi, step,
            function() return ns.db and ns.db[key] or def end,
            function(v)
                if ns.db then ns.db[key] = v end
                if ns.RefreshOverlay then ns.RefreshOverlay() end
            end, fmt)
        row:SetPoint("TOPLEFT", 14, y)
        set.pinSliders[#set.pinSliders + 1] = row
        return row
    end
    set.pinSliders = {}
    set.fontSize = dbSlider("noteFontSize", "Font size", 6, 72, 1, 14, -292, function(v) return string.format("%d", v) end)
    dbSlider("noteAlpha", "Alpha", 0, 100, 5, 100, -338, function(v) return string.format("%d%%", v) end)
    dbSlider("noteBgAlpha", "Background alpha", 0, 100, 5, 92, -384, function(v) return string.format("%d%%", v) end)
    dbSlider("noteScale", "Scale", 5, 200, 5, 100, -430, function(v) return string.format("%d%%", v) end)
    local alignLbl = W.Text(pin, 12, C.text)
    alignLbl:SetPoint("TOPLEFT", 14, -482)
    alignLbl:SetText("Text align")
    set.align = W.Segmented(pin, 240, { { key = "LEFT", label = "Left" }, { key = "CENTER", label = "Center" }, { key = "RIGHT", label = "Right" } },
        function() return ns.db and ns.db.noteAlign or "LEFT" end,
        function(k) if ns.db then ns.db.noteAlign = k end if ns.RefreshOverlay then ns.RefreshOverlay() end end)
    set.align:SetPoint("TOPLEFT", 160, -478)
    local strataLbl = W.Text(pin, 12, C.text)
    strataLbl:SetPoint("TOPLEFT", 14, -522)
    strataLbl:SetText("Frame strata")
    set.strata = W.Dropdown(pin, 240, function() return ns.db and ns.db.noteStrata or "BACKGROUND" end, function()
        local items = {}
        for _, k in ipairs(ns.NOTE_STRATA or { "MEDIUM" }) do items[#items + 1] = { key = k, label = k } end
        return { items = items, onPick = function(it)
            if ns.db then ns.db.noteStrata = it.key end
            set.strata:Refresh()
            if ns.RefreshOverlay then ns.RefreshOverlay() end
        end }
    end)
    set.strata:SetPoint("TOPLEFT", 160, -518)
    local reset = W.Button(pin, "Reset position and size", 200, function() if ns.ResetOverlay then ns.ResetOverlay() end end)
    reset:SetPoint("TOPLEFT", 14, -558)

    -- appearance
    local look = W.Card(set.areas.look.content, "Appearance", CW, 380)
    look:SetPoint("TOPLEFT", 0, 0)
    set.areas.look:SetContentHeight(392)
    set.swatches = W.Swatches(look, inner,
        function() return ns.db and ns.db.accent or "rust" end,
        function(k) if ns.db then ns.db.accent = k end end)
    set.swatches:SetPoint("TOPLEFT", 14, -34)
    set.scale = W.Slider(look, "Window size (also: drag the bottom right corner of the window)", inner, 0.6, 1.8, 0.05,
        function() return ns.db and ns.db.scale or 1 end,
        function(v)
            if ns.db then ns.db.scale = v end
            if frame then frame:SetScale(v) end
        end,
        function(v) return string.format("%d%%", math.floor(v * 100 + 0.5)) end)
    set.scale:SetPoint("TOPLEFT", 14, -92)
    local rs = W.Button(look, "Reset window size", 160, function()
        if ns.db then ns.db.scale = 1 end
        if frame then frame:SetScale(1) end
        set.scale:Refresh()
    end)
    rs:SetPoint("TOPLEFT", 14, -150)

    -- font
    local fl = W.Text(look, 12, C.text)
    fl:SetPoint("TOPLEFT", 14, -204)
    fl:SetText("Font")
    set.font = W.Dropdown(look, 320, function() return ns.Fonts and ns.Fonts.Label() or "" end, function()
        local items = {}
        if ns.Fonts then ns.Fonts.Scan() end
        for _, f in ipairs(ns.Fonts and ns.Fonts.List() or {}) do items[#items + 1] = { key = f.key, label = f.label } end
        return { items = items, onPick = function(it)
            ns.Fonts.Pick(it.key)
            set.font:Refresh()
            if set.fontPath then set.fontPath.edit:SetText("") end
        end }
    end)
    set.font:SetPoint("TOPLEFT", 14, -224)
    set.fontTitles = W.Toggle(look, "Use it for titles too", "Off keeps the fancy Morpheus font on page titles and the logo.", inner,
        function() return ns.Fonts and ns.Fonts.TitlesToo() end, function(v) if ns.Fonts then ns.Fonts.SetTitlesToo(v) end end)
    set.fontTitles:SetPoint("TOPLEFT", 14, -262)
    local cl = W.Text(look, 12, C.text)
    cl:SetPoint("TOPLEFT", 14, -314)
    cl:SetText("Custom font file (optional)")
    set.fontPath = W.Input(look, 420)
    set.fontPath:SetPoint("TOPLEFT", 14, -334)
    set.fontPath.edit:SetMaxLetters(200)
    set.fontPath.edit:SetScript("OnEnterPressed", function(self)
        self:ClearFocus()
        if ns.Fonts then ns.Fonts.SetCustom(self:GetText()) set.font:Refresh() end
    end)
    set.fontPath.edit:SetScript("OnEditFocusLost", function(self)
        if ns.Fonts and self:GetText() ~= ns.Fonts.CustomPath() then ns.Fonts.SetCustom(self:GetText()) set.font:Refresh() end
    end)
    local ch = W.Text(look, 10, C.dim)
    ch:SetPoint("LEFT", set.fontPath, "RIGHT", 10, 0)
    ch:SetWidth(inner - 440)
    ch:SetText("Press Enter. e.g. Interface\\AddOns\\MyFonts\\Roboto.ttf")

    showTab((ns.db and ns.db.settingsTab) or "log")
end

function ns.RefreshSettings()
    if not set.toggles then return end
    set.tabs:Refresh()
    local logging = ns.IsLogging and ns.IsLogging()
    local dc = logging and C.good or C.off
    set.dot:SetColorTexture(dc[1], dc[2], dc[3], 1)
    set.state:SetText(logging and "Combat log is |cff40d973ON|r" or "Combat log is |cff8c919cOFF|r")
    for _, row in ipairs(set.toggles) do row:Refresh() end
    for _, row in ipairs(set.noteToggles) do row:Refresh() end
    for _, row in ipairs(set.pinToggles) do row:Refresh() end
    for _, row in ipairs(set.pinSliders) do row:Refresh() end
    set.align:Refresh()
    set.sndAll:Refresh() set.sndMeme:Refresh() set.sndWipe:Refresh() set.chan:Refresh() set.sndDeath:Refresh() set.sndLevel:Refresh() set.sndVoice:Refresh()
    set.strata:Refresh()
    for _, row in pairs(set.ruleRows) do row.accept:Refresh() row.open:Refresh() row.pin:Refresh() end
    set.swatches:Refresh()
    set.scale:Refresh()
    if set.font then set.font:Refresh() set.fontTitles:Refresh() set.fontPath.edit:SetText(ns.Fonts and ns.Fonts.CustomPath() or "") end
end

ns.RegisterPage({ key = "plan",     label = "Plan",     title = "Raid plan",     sub = "Browse the imported plan and arrange your raid groups.", order = 10, build = buildPlan,     refresh = refreshPlan })
ns.RegisterPage({ key = "import",   label = "Import",   title = "Import plan",   sub = "Paste the string from the sheet's Addon Export tab.",    order = 20, build = buildImport })
ns.RegisterPage({ key = "export",   label = "Export",   title = "Export roster", sub = "Copy your guild or group into the sheet's Roster tab.",   order = 90, build = buildExport })
ns.RegisterPage({ key = "settings", label = "Settings", title = "Settings",      sub = "Combat logging, shared notes, appearance and sound.",            order = 100, build = buildSettings, refresh = ns.RefreshSettings })

-- ------------------------------------------------------------------ window
local built = {}      -- pages are built the first time they are opened (opening the window stays quick)
local function showPage(key)
    if LEADER_PAGES[key] and not ns.IsLeadershipRank() then
        ns.Print("The Leadership pages are for guild ranks 0 and 1.")
        key = (current and not LEADER_PAGES[current]) and current or (ns.plan and "plan" or "import")
    end
    current = key
    if not built[key] then
        built[key] = true
        local bd = defOf(key)
        if bd and bd.build and pageFrames[key] then bd.build(pageFrames[key]) end
    end
    for _, d in ipairs(ns.pageDefs) do
        local active = d.key == key
        navButtons[d.key]:SetActive(active)
        if active then
            pageFrames[d.key]:Show()
            headerTitle:SetText(d.title)
            headerSub:SetText(d.sub)
        else
            pageFrames[d.key]:Hide()
        end
    end
    local def = defOf(key)
    if def and def.refresh then def.refresh() end
end

local function createFrame()
    local f = W.Box(UIParent, C.bg, C.border, "YessirRaidToolsFrame")
    f:SetSize(FRAME_W, FRAME_H)
    f:SetPoint("CENTER")
    f:SetFrameStrata("HIGH")
    f:SetMovable(true)
    f:EnableMouse(true)
    f:SetClampedToScreen(true)
    f:SetScale((ns.db and ns.db.scale) or 1)
    f:Hide()

    local side = W.Rect(f, "BACKGROUND", C.side)
    side:SetPoint("TOPLEFT", 1, -1)
    side:SetPoint("BOTTOMLEFT", 1, 1)
    side:SetWidth(SIDE_W)
    local divider = W.Rect(f, "BORDER", C.border)
    divider:SetPoint("TOPLEFT", SIDE_W + 1, -1)
    divider:SetPoint("BOTTOMLEFT", SIDE_W + 1, 1)
    divider:SetWidth(1)
    -- accent corner marks instead of a bar across the top
    local corners = {}
    local function corner(p1, p2, x, y)
        local h = f:CreateTexture(nil, "OVERLAY")
        h:SetSize(12, 2)
        h:SetPoint(p1, f, p1, x, y)
        local v = f:CreateTexture(nil, "OVERLAY")
        v:SetSize(2, 12)
        v:SetPoint(p1, f, p1, x, y)
        corners[#corners + 1] = h
        corners[#corners + 1] = v
    end
    corner("TOPLEFT", nil, 0, 0)
    corner("TOPRIGHT", nil, 0, 0)
    corner("BOTTOMLEFT", nil, 0, 0)
    corner("BOTTOMRIGHT", nil, 0, 0)
    W.OnAccent(function() local r, g, b = W.Accent() for _, t in ipairs(corners) do t:SetColorTexture(r, g, b, 1) end end)

    -- logo: the picture in a small accent-edged frame, with the wordmark beside it
    local logoBox = W.Rect(f, "ARTWORK", C.border)
    logoBox:SetPoint("TOPLEFT", 16, -14)
    logoBox:SetSize(46, 46)
    W.OnAccent(function() local r, g, b = W.Accent() logoBox:SetColorTexture(r, g, b, 1) end)
    local logoPic = f:CreateTexture(nil, "OVERLAY")
    logoPic:SetTexture("Interface\\AddOns\\YessirRaidTools\\Media\\logo.tga")
    logoPic:SetPoint("TOPLEFT", logoBox, "TOPLEFT", 2, -2)
    logoPic:SetPoint("BOTTOMRIGHT", logoBox, "BOTTOMRIGHT", -2, 2)
    local logo = W.Heading(f, 19, C.text, "OUTLINE")
    logo:SetPoint("TOPLEFT", 70, -20)
    logo:SetText("YESSIR")
    W.OnAccent(function() local r, g, b = W.Accent() logo:SetTextColor(r, g, b, 1) end)
    local logoSub = W.Text(f, 9, C.dim)
    logoSub:SetPoint("TOPLEFT", 71, -42)
    logoSub:SetText("RAID TOOLS")

    -- sidebar: pages in groups, each under a small heading
    local GROUPS = {
        { "Planning", { "plan", "import", "export", "groups", "invites" } },
        { "Notes",    { "notes", "visual" } },
        { "Raid day", { "timers", "brez", "buffs", "gear", "loot", "fights" } },
        { "Extras",   { "addons", "meme" } },
        { "Leadership", { "specs", "attune", "dongbonus" } },
        { "Additional", { "versions", "profiles", "settings" } },
    }
    local byKey, placed = {}, {}
    for _, d in ipairs(ns.pageDefs) do byKey[d.key] = d end
    local rows = {}
    for _, g in ipairs(GROUPS) do
        local list = {}
        for _, k in ipairs(g[2]) do if byKey[k] then list[#list + 1] = byKey[k] placed[k] = true end end
        if g[1] == "Additional" then
            for _, d in ipairs(ns.pageDefs) do if not placed[d.key] then list[#list + 1] = d placed[d.key] = true end end
        end
        if #list > 0 then
            rows[#rows + 1] = { heading = g[1], leader = g[1] == "Leadership" }
            for _, d in ipairs(list) do rows[#rows + 1] = { def = d, leader = LEADER_PAGES[d.key] == true } end
        end
    end
    local HEAD_H = 22
    for _, r in ipairs(rows) do
        if r.heading then
            r.frame = W.NavHeading(f, r.heading, SIDE_W)
        else
            local key = r.def.key
            r.frame = W.NavButton(f, r.def.label, SIDE_W, function() showPage(key) end)
            navButtons[key] = r.frame
        end
    end
    -- positions the sidebar; the Leadership heading and its pages are left out unless you are guild rank 0 or 1
    relayoutSidebar = function()
        local lead = ns.IsLeadershipRank()
        leadState = lead
        local nItems, nHeads = 0, 0
        for _, r in ipairs(rows) do
            if lead or not r.leader then
                if r.def then nItems = nItems + 1 else nHeads = nHeads + 1 end
            end
        end
        local step = math.min(34, math.floor((FRAME_H - 86 - 60 - nHeads * HEAD_H) / math.max(1, nItems)))
        local y = 84
        for _, r in ipairs(rows) do
            if r.leader and not lead then
                r.frame:Hide()
            else
                r.frame:Show()
                r.frame:ClearAllPoints()
                if r.heading then
                    r.frame:SetPoint("TOPLEFT", 1, -y - 4)
                    y = y + HEAD_H
                else
                    r.frame:SetHeight(step - 2)
                    r.frame:SetPoint("TOPLEFT", 1, -y)
                    y = y + step
                end
            end
        end
        if not lead and current and LEADER_PAGES[current] then showPage(ns.plan and "plan" or "import") end
    end
    relayoutSidebar()

    local ver = W.Text(f, 10, C.dim)
    ver:SetPoint("BOTTOMLEFT", 18, 34)
    ver:SetText("v" .. tostring(ns.version or "1.7.0") .. " test-combined-14")
    local cmds = W.Text(f, 10, C.dim)
    cmds:SetPoint("BOTTOMLEFT", 18, 18)
    cmds:SetText("/yrt   /yessir")

    local header = CreateFrame("Frame", nil, f)
    header:SetPoint("TOPLEFT", SIDE_W + 2, -3)
    header:SetPoint("TOPRIGHT", -1, -3)
    header:SetHeight(58)
    header:EnableMouse(true)
    header:RegisterForDrag("LeftButton")
    header:SetScript("OnDragStart", function() f:StartMoving() end)
    header:SetScript("OnDragStop", function() f:StopMovingOrSizing() end)
    headerTitle = W.Heading(header, 20, C.text)
    headerTitle:SetPoint("TOPLEFT", 16, -14)
    headerSub = W.Text(header, 11, C.dim)
    headerSub:SetPoint("TOPLEFT", 16, -38)

    local close = CreateFrame("Button", nil, f)
    close:SetSize(34, 34)
    close:SetPoint("TOPRIGHT", -6, -8)
    close:SetFrameLevel(f:GetFrameLevel() + 40)      -- above the drag header so it gets the click
    close:EnableMouse(true)
    close:RegisterForClicks("LeftButtonUp")
    close.text = W.Text(close, 14, C.dim)
    close.text:SetPoint("CENTER", 0, 0)
    close.text:SetText("X")
    close:SetScript("OnEnter", function() close.text:SetTextColor(C.bad[1], C.bad[2], C.bad[3], 1) end)
    close:SetScript("OnLeave", function() close.text:SetTextColor(C.dim[1], C.dim[2], C.dim[3], 1) end)
    close:SetScript("OnClick", function() f:Hide() end)
    ns.ui.closeButton = close

    -- resize grip (bottom right): dragging it scales the whole window
    local grip = CreateFrame("Button", nil, f)
    grip:SetSize(20, 20)
    grip:SetPoint("BOTTOMRIGHT", -2, 2)
    grip:SetFrameLevel(f:GetFrameLevel() + 20)
    for k = 1, 3 do
        local t = grip:CreateTexture(nil, "OVERLAY")
        t:SetSize(2, 2 + k * 4)
        t:SetPoint("BOTTOMRIGHT", -3 - (3 - k) * 4, 3)
        t:SetColorTexture(C.dim[1], C.dim[2], C.dim[3], 0.9)
    end
    grip:SetScript("OnMouseDown", function()
        local x0, y0 = GetCursorPosition()
        local ps = UIParent:GetEffectiveScale()
        local s0 = f:GetScale()
        local left, top = (f:GetLeft() or 0) * s0, (f:GetTop() or 0) * s0
        grip:SetScript("OnUpdate", function()
            local x, y = GetCursorPosition()
            if not x then return end
            local newW = FRAME_W * s0 + (x - x0) / ps
            local newH = FRAME_H * s0 + (y0 - y) / ps
            local s = math.max(newW / FRAME_W, newH / FRAME_H)
            s = math.floor(math.min(1.8, math.max(0.6, s)) * 100 + 0.5) / 100
            f:SetScale(s)
            f:ClearAllPoints()
            f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left / s, top / s)
            if ns.db then ns.db.scale = s end
        end)
    end)
    grip:SetScript("OnMouseUp", function()
        grip:SetScript("OnUpdate", nil)
        if set.scale then set.scale:Refresh() end
    end)
    grip:SetScript("OnHide", function() grip:SetScript("OnUpdate", nil) end)

    local body = CreateFrame("Frame", nil, f)
    body:SetPoint("TOPLEFT", SIDE_W + 18, -68)
    body:SetPoint("BOTTOMRIGHT", -16, 14)
    for _, d in ipairs(ns.pageDefs) do
        local page = CreateFrame("Frame", nil, body)
        page:SetAllPoints()
        page:Hide()
        pageFrames[d.key] = page
    end

    f:SetScript("OnShow", function() ns.RefreshUI() end)
    if UISpecialFrames then table.insert(UISpecialFrames, "YessirRaidToolsFrame") end
    return f
end

local rankWatch = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_GUILD_UPDATE", "GUILD_ROSTER_UPDATE", "PLAYER_ENTERING_WORLD" }) do pcall(rankWatch.RegisterEvent, rankWatch, e) end
rankWatch:SetScript("OnEvent", function()
    if relayoutSidebar and frame and frame:IsShown() and ns.IsLeadershipRank() ~= leadState then relayoutSidebar() end
end)

function ns.ShowUI(page)
    if not frame then frame = createFrame() end
    frame:Show()
    if relayoutSidebar then relayoutSidebar() end
    if ns.db and ns.db.minLevel and ns.SetExportLevel then ns.SetExportLevel(ns.db.minLevel) end
    showPage(page or (ns.plan and "plan" or "import"))
end

function ns.ApplyWindowScale()
    if frame and ns.db then frame:SetScale(ns.db.scale or 1) end
end

function ns.ToggleUI()
    if frame and frame:IsShown() then frame:Hide() else ns.ShowUI() end
end

function ns.IsUIShown()
    return frame and frame:IsShown() or false
end
