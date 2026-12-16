-- PageLootMaster.lua: the "Loot Master" page (guild ranks 0 and 1). Tabs: Session, Council, History, Gear, Test.
local addonName, ns = ...
local W = ns.W
local C = W.C
local PAGE_W, BODY_H = ns.PAGE_W, ns.BODY_H
local M = ns.LM

local lp = { tab = "session", day = nil, search = "", hrows = {}, crows = {}, selId = nil, gearKey = nil, grows = {} }
ns.ui.lootmaster = lp

local TABS = { { key = "session", label = "Session" }, { key = "council", label = "Council" }, { key = "history", label = "History" },
    { key = "gear", label = "Gear" }, { key = "test", label = "Test" } }
local BODY_Y = -40

local function classHex(class)
    local cc = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    if not cc then return "|cffffffff" end
    return string.format("|cff%02x%02x%02x", math.floor(cc.r * 255 + 0.5), math.floor(cc.g * 255 + 0.5), math.floor(cc.b * 255 + 0.5))
end

local function plainDate(day)
    local y, mo, d = string.match(day or "", "^(%d+)%-(%d+)%-(%d+)$")
    if not y then return day or "" end
    local names = { "Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec" }
    return names[tonumber(mo)] .. " " .. tonumber(d) .. ", " .. y
end

local function clock(t)
    return (date and date("%H:%M", t)) or "?"
end

local function setTab(key)
    lp.tab = key
    for k, f in pairs(lp.panes or {}) do f:SetShown(k == key) end
    if lp.tabs then lp.tabs:Refresh() end
    ns.RefreshLootMaster()
end
ns.LootMasterTab = function(key) if lp.panes and lp.panes[key] then setTab(key) else lp.tab = key end end

-- ------------------------------------------------------------------ session tab
local function buildSession(pane)
    lp.modeLbl = W.Text(pane, 12, C.text)
    lp.modeLbl:SetPoint("TOPLEFT", 0, -4)
    lp.modeLbl:SetText("How loot is handed out")
    lp.mode = W.Segmented(pane, 360, { { key = "auto", label = "Auto (by raid size)" }, { key = "council", label = "Loot council" }, { key = "rolls", label = "Rolls" } },
        function() return M.Config().mode end, function(k) M.SetMode(k) ns.RefreshLootMaster() end)
    lp.mode:SetPoint("TOPLEFT", 0, -22)
    lp.modeNow = W.Text(pane, 11, C.dim)
    lp.modeNow:SetPoint("TOPLEFT", 0, -54)
    lp.modeNow:SetWidth(360)

    lp.timer = W.Slider(pane, "Time to answer (seconds)", 360, 15, 120, 5,
        function() return M.Config().timer end, function(v) M.Config().timer = v end, function(v) return tostring(v) .. "s" end)
    lp.timer:SetPoint("TOPLEFT", 0, -76)

    lp.announce = W.Toggle(pane, "Announce winners in raid chat", "Posts \"Name wins [item] (how)\" for every award.", 360,
        function() return M.Config().announce end, function(v) M.Config().announce = v end)
    lp.announce:SetPoint("TOPLEFT", 0, -128)
    lp.announceStart = W.Toggle(pane, "Post the item list in raid chat", "When a council starts. Raiders without the addon see what is handed out.", 360,
        function() return M.Config().announceStart end, function(v) M.Config().announceStart = v end)
    lp.announceStart:SetPoint("TOPLEFT", 0, -180)
    lp.offer = W.Toggle(pane, "Offer to send items when I open a corpse", "A small popup with a Send to raid button.", 360,
        function() return M.Config().autoOffer end, function(v) M.Config().autoOffer = v end)
    lp.offer:SetPoint("TOPLEFT", 0, -232)

    lp.bags = W.Toggle(pane, "Hand out items from my bags (trade)", "Not just the corpse: winners without master loot are traded the item, placed in the trade window for you.", 360,
        function() return M.Config().bags end, function(v) M.Config().bags = v ns.RefreshLootMaster() end)
    lp.bags:SetPoint("TOPLEFT", 0, -284)
    lp.autoBags = W.Toggle(pane, "List gear I loot myself automatically", "Epic gear you pick up in a group joins the waiting list.", 360,
        function() return M.Config().autoBags end, function(v) M.Config().autoBags = v end)
    lp.autoBags:SetPoint("TOPLEFT", 0, -336)

    local deLbl = W.Text(pane, 12, C.text)
    deLbl:SetPoint("TOPLEFT", 0, -392)
    deLbl:SetText("Disenchanter characters (separate with commas)")
    lp.de = W.Input(pane, 340)
    lp.de:SetPoint("TOPLEFT", 0, -410)
    lp.de.edit:SetMaxLetters(120)
    local deHint = W.Text(pane, 10, C.dim)
    deHint:SetPoint("TOPLEFT", 0, -442)
    deHint:SetWidth(380)
    deHint:SetText("The Disenchant button gives the item to the first one on this list who is in the raid.")
    lp.de.edit:SetScript("OnEditFocusLost", function(self)
        M.Config().de = self:GetText() or ""
    end)

    lp.autoLow = W.Toggle(pane, "Loot automatically as master looter", "Items in the loot window go straight to the character below (you, if the box is empty), without clicking each one.", 360,
        function() return M.Config().autoLow end, function(v) M.Config().autoLow = v and true or false end)
    lp.autoLow:SetPoint("TOPLEFT", 0, -468)
    lp.autoLowTo = W.Input(pane, 340)
    lp.autoLowTo:SetPoint("TOPLEFT", 0, -522)
    lp.autoLowTo.edit:SetMaxLetters(40)
    lp.autoLowTo.edit:SetScript("OnEditFocusLost", function(self)
        M.Config().autoLowTo = self:GetText() or ""
    end)
    lp.autoLowAll = W.Toggle(pane, "Epics too (no council for these)", "On: every item goes to that character, epics included. Off: items at or above the council minimum quality stay for the council.", 350,
        function() return M.Config().autoLowAll end, function(v) M.Config().autoLowAll = v and true or false end)
    lp.autoLowAll:SetPoint("TOPLEFT", 400, -396)
    local alHint = W.Text(pane, 10, C.dim)
    alHint:SetPoint("TOPLEFT", 0, -552)
    alHint:SetWidth(380)
    alHint:SetText("Name of who gets the loot. Leave empty to get it yourself.")

    -- right column: the session
    local x = 400
    local head = W.Text(pane, 12, C.text)
    head:SetPoint("TOPLEFT", x, -4)
    head:SetText("Session")
    lp.sess = W.Text(pane, 11, C.dim)
    lp.sess:SetPoint("TOPLEFT", x, -24)
    lp.sess:SetWidth(PAGE_W - x - 4)
    lp.start = W.Button(pane, "Send items to raid", 150, function()
        local items = M.pending
        if #items == 0 then items = M.ReadLootWindow() end
        M.Start(items, {})
    end, true)
    lp.start:SetPoint("TOPLEFT", x, -92)
    lp.clear = W.Button(pane, "Clear waiting", 110, function() M.ClearPending() end)
    lp.clear:SetPoint("LEFT", lp.start, "RIGHT", 8, 0)
    lp.addBags = W.Button(pane, "Add from my bags", 140, function()
        if not M.Config().bags then ns.Print("Turn on \"Hand out items from my bags\" first.") return end
        ns.Print(M.AddFromBags() .. " item(s) from your bags added.")
    end)
    lp.addAll = W.Button(pane, "Add all loot at once", 160, function()
        local n = M.AddAll(true)
        ns.Print(n .. " item(s) added.")
    end)
    lp.addAll:SetPoint("TOPLEFT", x, -194)
    lp.owedBtn = W.Button(pane, "Loot to hand out", 130, function() if ns.LMUI and ns.LMUI.ToggleOwed then ns.LMUI.ToggleOwed() end end)
    lp.owedBtn:SetPoint("LEFT", lp.addAll, "RIGHT", 8, 0)
    lp.addBags:SetPoint("TOPLEFT", x, -126)
    lp.endBtn = W.Button(pane, "End session", 100, function() M.End() end)
    lp.endBtn:SetPoint("LEFT", lp.addBags, "RIGHT", 8, 0)
    lp.pend = W.Text(pane, 11, C.text)
    lp.pend:SetPoint("TOPLEFT", x, -456)
    lp.pend:SetWidth(PAGE_W - x - 4)
    lp.openL = W.Button(pane, "Council window", 120, function() if ns.LMUI then ns.LMUI.ShowLeader() end end)
    lp.openL:SetPoint("TOPLEFT", x, -160)
    lp.openR = W.Button(pane, "Answer window", 120, function() if ns.LMUI then ns.LMUI.ShowResponse() end end)
    lp.openR:SetPoint("LEFT", lp.openL, "RIGHT", 8, 0)
    lp.how = W.Text(pane, 11, C.dim)
    lp.how:SetPoint("TOPLEFT", x, -232)
    lp.how:SetWidth(PAGE_W - x - 4)
    lp.how:SetText("Open a corpse as master looter and press Send items to raid. Loot from several corpses piles up on the list: press Add all loot at once for what is in the open window and your bags, then send everything in one session. Or add items by hand: /yclc add and shift-click items (several at once is fine), then /yclc start.\n\nThe winner gets the item through master loot while the corpse is open. Items in your bags are traded: the trade opens and the item is placed for you. Every award goes into the History tab.")
end

local function refreshSession()
    local s = M.session
    local size = M.RaidSize()
    lp.modeNow:SetText("Now: " .. M.ModeLabel() .. (size > 1 and (" (raid size " .. size .. ")") or " (not in a group yet)"))
    lp.mode:Refresh()
    lp.timer:Refresh() lp.announce:Refresh() lp.announceStart:Refresh() lp.offer:Refresh()
    lp.de.edit:SetText(M.Config().de or "")
    lp.autoLow:Refresh() lp.autoLowAll:Refresh()
    lp.autoLowTo.edit:SetText(M.Config().autoLowTo or "")
    local text
    if s then
        local n, done = 0, 0
        for _, it in pairs(s.items) do n = n + 1 if it.state == "awarded" then done = done + 1 end end
        text = string.format("Running: %s, %s. %d item(s), %d handed out.%s", s.boss ~= "" and s.boss or "drops", M.ModeLabel(s.mode), n, done,
            s.solo and " (solo test)" or (s.test and " (test awards)" or ""))
    else
        text = string.format("No session. %d item(s) waiting to be sent.", #M.pending)
    end
    lp.sess:SetText(text)
    lp.bags:Refresh() lp.autoBags:Refresh()
    lp.addBags:SetShown(M.Config().bags and true or false)
    lp.autoBags:SetShown(M.Config().bags and true or false)
    local links = {}
    for _, it in ipairs(M.pending) do links[#links + 1] = it.link end
    lp.pend:SetText(#links > 0 and ("Waiting to be sent:\n" .. table.concat(links, "\n")) or "")
end

-- ------------------------------------------------------------------ council tab
local CROW = 24

local function buildCouncil(pane)
    local t = W.Text(pane, 11, C.dim)
    t:SetPoint("TOPLEFT", 0, -2)
    t:SetWidth(PAGE_W)
    t:SetText("Tick the people who vote. The loot master always counts as council. The list is kept for the next raid and goes out with every loot session.")
    lp.addRanks = W.Button(pane, "Add guild ranks 0 and 1 in the raid", 230, function()
        local S = ns.Specs
        if S and #S.roster == 0 then S.ReadRoster() end
        local rank = {}
        for _, m in ipairs(S and S.roster or {}) do rank[m.key] = tonumber(m.rankIndex) end
        local n = 0
        for _, g in ipairs(ns.ReadGroup()) do
            if rank[g.name] and rank[g.name] <= 1 then M.SetCouncil(g.display, true) n = n + 1 end
        end
        ns.Print("Added " .. n .. " officer(s) from your group to the council.")
    end, true)
    lp.addRanks:SetPoint("TOPLEFT", 0, -26)
    lp.clearCouncil = W.Button(pane, "Clear council", 110, function()
        for _, c in ipairs(M.CouncilList()) do M.SetCouncil(c.name, false) end
    end)
    lp.clearCouncil:SetPoint("LEFT", lp.addRanks, "RIGHT", 8, 0)
    lp.addName = W.Input(pane, 170)
    lp.addName:SetPoint("LEFT", lp.clearCouncil, "RIGHT", 16, 0)
    lp.addBtn = W.Button(pane, "Add by name", 100, function()
        local n = lp.addName.edit:GetText()
        if n and n ~= "" then M.SetCouncil(n, true) lp.addName.edit:SetText("") end
    end)
    lp.addBtn:SetPoint("LEFT", lp.addName, "RIGHT", 8, 0)
    lp.councilCount = W.Text(pane, 11, C.dim)
    lp.councilCount:SetPoint("TOPLEFT", 0, -62)
    lp.clist = W.ScrollArea(pane, PAGE_W, BODY_H - 120)
    lp.clist:SetPoint("TOPLEFT", 0, -82)
end

local function refreshCouncil()
    local rows, seen = {}, {}
    local S = ns.Specs
    local rankOf = {}
    for _, m in ipairs(S and S.roster or {}) do rankOf[m.key] = m end
    for _, g in ipairs(ns.ReadGroup()) do
        seen[g.name] = true
        rows[#rows + 1] = { key = g.name, name = g.display, class = g.class, rank = rankOf[g.name] and rankOf[g.name].rank or "" }
    end
    for _, c in ipairs(M.CouncilList()) do
        if not seen[c.key] then
            rows[#rows + 1] = { key = c.key, name = c.name, class = rankOf[c.key] and rankOf[c.key].class, rank = (rankOf[c.key] and rankOf[c.key].rank or "") .. " (not in group)" }
        end
    end
    table.sort(rows, function(a, b)
        local ca, cb = M.IsCouncil(a.key), M.IsCouncil(b.key)
        if ca ~= cb then return ca end
        return a.key < b.key
    end)
    for i, e in ipairs(rows) do
        local r = lp.crows[i]
        if not r then
            r = CreateFrame("Button", nil, lp.clist.content)
            r:SetSize(PAGE_W - 12, CROW)
            r:SetPoint("TOPLEFT", 0, -(i - 1) * CROW)
            r.box = W.Box(r, C.input, C.border)
            r.box:SetSize(16, 16)
            r.box:SetPoint("LEFT", 4, 0)
            r.fill = W.Rect(r.box, "OVERLAY", { 0.96, 0.78, 0.45, 1 })
            r.fill:SetPoint("TOPLEFT", 3, -3)
            r.fill:SetPoint("BOTTOMRIGHT", -3, 3)
            r.bg = W.Rect(r, "BACKGROUND", { 0.8, 0.48, 0.31, 0 })
            r.bg:SetAllPoints()
            r.name = W.Text(r, 12, C.text)
            r.name:SetPoint("LEFT", 30, 0)
            r.name:SetWidth(220)
            r.rank = W.Text(r, 11, C.dim)
            r.rank:SetPoint("LEFT", 260, 0)
            r:SetScript("OnClick", function() M.SetCouncil(r.display, not M.IsCouncil(r.key)) end)
            lp.crows[i] = r
        end
        r.key, r.display = e.key, e.name
        r:Show()
        local on = M.IsCouncil(e.key)
        r.fill:SetShown(on)
        r.bg:SetColorTexture(0.8, 0.48, 0.31, on and 0.22 or 0)
        r.name:SetText(classHex(e.class) .. e.name .. "|r")
        r.rank:SetText((on and "|cffffd24aOn the council|r  " or "") .. tostring(e.rank or ""))
    end
    for i = #rows + 1, #lp.crows do lp.crows[i]:Hide() end
    lp.clist:SetContentHeight(math.max(#rows * CROW, 10))
    local n = #M.CouncilList()
    lp.councilCount:SetText(n .. " council member(s)" .. (n == 0 and ": only the loot master votes until you add some." or "."))
end

-- ------------------------------------------------------------------ history tab
local HROW = 22
local HCOLS = { time = 0, item = 50, who = 250, how = 370, boss = 520, by = 640 }

local function dayLabel(d) return plainDate(d.day) .. " (" .. d.n .. ")" end

local function buildHistory(pane)
    lp.prev = W.Button(pane, "<", 28, function() ns.LootMasterStep(1) end)
    lp.prev:SetPoint("TOPLEFT", 0, 0)
    lp.dayPick = W.Dropdown(pane, 190, function()
        if lp.search ~= "" then return "All days" end
        return lp.day and plainDate(lp.day) or "No awards yet"
    end, function()
        local items = {}
        for _, d in ipairs(M.Days()) do items[#items + 1] = { key = d.day, label = dayLabel(d) } end
        return { items = items, onPick = function(it) lp.day = it.key lp.search = "" lp.searchBox.edit:SetText("") ns.RefreshLootMaster() end }
    end)
    lp.dayPick:SetPoint("LEFT", lp.prev, "RIGHT", 4, 0)
    lp.next = W.Button(pane, ">", 28, function() ns.LootMasterStep(-1) end)
    lp.next:SetPoint("LEFT", lp.dayPick, "RIGHT", 4, 0)
    lp.today = W.Button(pane, "Today", 60, function() lp.day = M.DayOf(time()) lp.search = "" lp.searchBox.edit:SetText("") ns.RefreshLootMaster() end)
    lp.today:SetPoint("LEFT", lp.next, "RIGHT", 6, 0)
    local sl = W.Text(pane, 11, C.dim)
    sl:SetPoint("LEFT", lp.today, "RIGHT", 16, 0)
    sl:SetText("Search")
    lp.searchBox = W.Input(pane, 190)
    lp.searchBox:SetPoint("LEFT", sl, "RIGHT", 8, 0)
    lp.searchBox.edit:SetScript("OnTextChanged", function(self)
        local v = self:GetText() or ""
        if v ~= lp.search then lp.search = v ns.RefreshLootMaster() end
    end)
    lp.clearSearch = W.Button(pane, "Clear", 50, function() lp.search = "" lp.searchBox.edit:SetText("") ns.RefreshLootMaster() end)
    lp.clearSearch:SetPoint("LEFT", lp.searchBox, "RIGHT", 6, 0)

    lp.hstatus = W.Text(pane, 11, C.dim)
    lp.hstatus:SetPoint("TOPLEFT", 0, -34)
    lp.hstatus:SetWidth(PAGE_W)
    local labels = { time = "TIME", item = "ITEM", who = "WINNER", how = "HOW", boss = "BOSS", by = "AWARDED BY" }
    for key, x in pairs(HCOLS) do
        local h = W.Text(pane, 10, C.dim)
        h:SetPoint("TOPLEFT", x + 4, -56)
        h:SetText(labels[key])
    end
    lp.hlist = W.ScrollArea(pane, PAGE_W, BODY_H - 148)
    lp.hlist:SetPoint("TOPLEFT", 0, -72)
    lp.hempty = W.Text(pane, 12, C.dim)
    lp.hempty:SetPoint("TOPLEFT", 4, -84)
    lp.hempty:SetWidth(PAGE_W - 20)

    local by = -(BODY_H - 70)
    lp.undo = W.Button(pane, "Undo selected award", 150, function()
        if lp.selId then
            M.Undo(lp.selId)
            lp.selId = nil
        else
            ns.Print("Click an award in the list first.")
        end
    end)
    lp.undo:SetPoint("TOPLEFT", 0, by)
    lp.sync = W.Button(pane, "Sync with leaders", 130, function()
        if M.Sync() then lp.hstatus:SetText("Asked the other leaders for their history. New awards appear here within a few seconds.") end
    end)
    lp.sync:SetPoint("LEFT", lp.undo, "RIGHT", 8, 0)
    lp.purge = W.Button(pane, "Remove test awards", 140, function()
        W.Confirm("Remove every test award for all leaders?", function() ns.Print("Removed " .. M.PurgeTest() .. " test award(s).") end)
    end)
    lp.purge:SetPoint("LEFT", lp.sync, "RIGHT", 8, 0)
end

function ns.LootMasterStep(dir)
    local days = M.Days()
    if #days == 0 then return end
    local at = 1
    for i, d in ipairs(days) do if d.day == lp.day then at = i end end
    at = math.max(1, math.min(#days, at + (dir > 0 and 1 or -1)))      -- "<" goes to the previous (older) day
    lp.day = days[at].day
    lp.search = ""
    if lp.searchBox then lp.searchBox.edit:SetText("") end
    ns.RefreshLootMaster()
end

local function refreshHistory()
    local days = M.Days()
    if not lp.day or (#days > 0 and lp.search == "" and not (function() for _, d in ipairs(days) do if d.day == lp.day then return true end end end)()) then
        lp.day = days[1] and days[1].day or M.DayOf(time())
    end
    lp.dayPick:Refresh()
    local rows = (lp.search ~= "") and M.Query(nil, lp.search) or M.Query(lp.day, "")
    for i, e in ipairs(rows) do
        local r = lp.hrows[i]
        if not r then
            r = CreateFrame("Button", nil, lp.hlist.content)
            r:SetSize(PAGE_W - 12, HROW)
            r:SetPoint("TOPLEFT", 0, -(i - 1) * HROW)
            r.bg = W.Rect(r, "BACKGROUND", { 0.2, 0.17, 0.14, 0 })
            r.bg:SetAllPoints()
            r.time = W.Text(r, 11, C.dim) r.time:SetPoint("LEFT", HCOLS.time + 4, 0) r.time:SetWidth(46)
            r.item = W.Text(r, 11, C.text) r.item:SetPoint("LEFT", HCOLS.item + 4, 0) r.item:SetWidth(196)
            r.who = W.Text(r, 11, C.text) r.who:SetPoint("LEFT", HCOLS.who + 4, 0) r.who:SetWidth(116)
            r.how = W.Text(r, 11, C.dim) r.how:SetPoint("LEFT", HCOLS.how + 4, 0) r.how:SetWidth(146)
            r.boss = W.Text(r, 11, C.dim) r.boss:SetPoint("LEFT", HCOLS.boss + 4, 0) r.boss:SetWidth(116)
            r.by = W.Text(r, 11, C.dim) r.by:SetPoint("LEFT", HCOLS.by + 4, 0) r.by:SetWidth(96)
            r.tipHit = CreateFrame("Frame", nil, r)
            r.tipHit:SetPoint("LEFT", HCOLS.item, 0)
            r.tipHit:SetSize(196, HROW)
            r.tipHit:EnableMouse(true)
            r.tipHit:SetScript("OnEnter", function(self)
                if GameTooltip and self.link then
                    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                    pcall(GameTooltip.SetHyperlink, GameTooltip, self.link)
                    GameTooltip:Show()
                end
            end)
            r.tipHit:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
            r.whoHit = CreateFrame("Button", nil, r)
            r.whoHit:SetPoint("LEFT", HCOLS.who, 0)
            r.whoHit:SetSize(116, HROW)
            r.whoHit:SetScript("OnClick", function()
                if r.name then lp.search = r.name lp.searchBox.edit:SetText(r.name) ns.RefreshLootMaster() end
            end)
            r:SetScript("OnClick", function() lp.selId = r.id ns.RefreshLootMaster() end)
            lp.hrows[i] = r
        end
        r.id, r.name = e.id, e.who
        r.tipHit.link = e.link
        r:Show()
        r.bg:SetColorTexture(0.2, 0.17, 0.14, lp.selId == e.id and 0.9 or 0)
        r.time:SetText(clock(e.t))
        r.item:SetText(e.link)
        r.who:SetText(e.who)
        r.how:SetText((e.test and "|cffffd24a[test]|r " or "") .. (e.how or ""))
        r.boss:SetText(e.boss or "")
        r.by:SetText(e.by or "")
    end
    for i = #rows + 1, #lp.hrows do lp.hrows[i]:Hide() end
    lp.hlist:SetContentHeight(math.max(#rows * HROW, 10))
    if #rows == 0 then
        lp.hempty:SetText(lp.search ~= "" and "Nothing matches that search." or "No awards on this day yet. Awards from loot sessions appear here and sync to the other leaders.")
        lp.hstatus:SetText("")
    else
        lp.hempty:SetText("")
        if lp.search ~= "" then
            lp.hstatus:SetText(string.format("%d award(s) match \"%s\" across every day. Click a winner's name to search for them.", #rows, lp.search))
        else
            lp.hstatus:SetText(string.format("%d award(s) on %s. Click a winner's name to see everything they have won.", #rows, plainDate(lp.day)))
        end
    end
end

-- ------------------------------------------------------------------ gear tab
local GROWS = 17

local function buildGear(pane)
    local t = W.Text(pane, 11, C.dim)
    t:SetPoint("TOPLEFT", 0, -2)
    t:SetWidth(PAGE_W)
    t:SetText("What a raider wears (last inspect on the Gear page) with the items awarded to them in the last 28 days laid over it, so new gear shows up before anyone inspects.")
    lp.gearPick = W.Dropdown(pane, 240, function()
        return lp.gearName or "Choose a raider"
    end, function()
        local items, seen = {}, {}
        for _, g in ipairs(ns.ReadGroup()) do
            seen[g.name] = true
            items[#items + 1] = { key = g.name, label = g.display }
        end
        for _, e in ipairs(M.Query(nil, "")) do
            local k = string.lower(e.who or "")
            if k ~= "" and not seen[k] then seen[k] = true items[#items + 1] = { key = k, label = e.who } end
        end
        table.sort(items, function(a, b) return a.key < b.key end)
        return { items = items, search = true, onPick = function(it) lp.gearKey, lp.gearName = it.key, it.label ns.RefreshLootMaster() end }
    end)
    lp.gearPick:SetPoint("TOPLEFT", 0, -24)
    lp.gearStatus = W.Text(pane, 11, C.dim)
    lp.gearStatus:SetPoint("LEFT", lp.gearPick, "RIGHT", 12, 0)
    lp.gearStatus:SetWidth(460)
    for key, x in pairs({ slot = 0, wear = 100, award = 380 }) do
        local h = W.Text(pane, 10, C.dim)
        h:SetPoint("TOPLEFT", x + 4, -62)
        h:SetText(({ slot = "SLOT", wear = "WEARING (LAST INSPECT)", award = "AWARDED LATELY" })[key])
    end
    for i = 1, GROWS do
        local r = CreateFrame("Frame", nil, pane)
        r:SetSize(PAGE_W, 26)
        r:SetPoint("TOPLEFT", 0, -78 - (i - 1) * 26)
        r.bg = W.Rect(r, "BACKGROUND", { 0.3, 0.26, 0.12, 0 })
        r.bg:SetAllPoints()
        r.slot = W.Text(r, 11, C.dim) r.slot:SetPoint("LEFT", 4, 0) r.slot:SetWidth(90)
        r.wear = W.Text(r, 11, C.text) r.wear:SetPoint("LEFT", 104, 0) r.wear:SetWidth(270)
        r.award = W.Text(r, 11, C.text) r.award:SetPoint("LEFT", 384, 0) r.award:SetWidth(360)
        lp.grows[i] = r
    end
end

local GEAR_ORDER = { 1, 2, 3, 15, 5, 9, 10, 6, 7, 8, 11, 12, 13, 14, 16, 17, 18 }

local function refreshGear()
    lp.gearPick:Refresh()
    local key = lp.gearKey
    local awarded = key and M.AwardedBySlot(key, 28) or {}
    local rec = key and ns.Gear and ns.Gear.data[key]
    local slots = rec and rec.slots or {}
    for i, id in ipairs(GEAR_ORDER) do
        local r = lp.grows[i]
        r.slot:SetText(M.SLOT_NAMES[id] or tostring(id))
        local w = slots[id]
        r.wear:SetText(w and w.link or "|cff8c919c-|r")
        local a = awarded[id]
        if a then
            local same = w and w.itemId and tonumber(string.match(a.link, "item:(%d+)")) == w.itemId
            r.award:SetText(a.link .. " |cff8c919c" .. plainDate(a.day) .. (same and ", seen by inspect" or ", not inspected yet") .. "|r")
            r.bg:SetColorTexture(0.3, 0.26, 0.12, same and 0 or 0.5)
        else
            r.award:SetText("")
            r.bg:SetColorTexture(0.3, 0.26, 0.12, 0)
        end
    end
    if not key then
        lp.gearStatus:SetText("")
    else
        local n = 0
        for _ in pairs(awarded) do n = n + 1 end
        lp.gearStatus:SetText((rec and rec.state == "ok") and (n .. " recent award(s) laid over the last inspect.") or (n .. " recent award(s). Not inspected yet (Gear page > Scan group)."))
    end
end

-- ------------------------------------------------------------------ test tab
local function buildTest(pane)
    local t = W.Text(pane, 12, C.text)
    t:SetPoint("TOPLEFT", 0, -2)
    t:SetWidth(PAGE_W)
    t:SetText("Try everything without a raid or a boss.")
    local a = W.Button(pane, "Solo test: loot council", 170, function() M.TestSolo("council") end, true)
    a:SetPoint("TOPLEFT", 0, -28)
    local b = W.Button(pane, "Solo test: rolls", 130, function() M.TestSolo("rolls") end, true)
    b:SetPoint("LEFT", a, "RIGHT", 8, 0)
    local c = W.Button(pane, "Live test (real group)", 170, function() M.TestLive() end)
    c:SetPoint("LEFT", b, "RIGHT", 8, 0)
    local d = W.Button(pane, "Add fake raiders", 130, function() M.FakeRaiders(6) end)
    d:SetPoint("TOPLEFT", 0, -62)
    local e = W.Button(pane, "Remove test awards", 150, function() ns.Print("Removed " .. M.PurgeTest() .. " test award(s).") end)
    e:SetPoint("LEFT", d, "RIGHT", 8, 0)
    local f = W.Button(pane, "End session", 100, function() M.End() end)
    f:SetPoint("LEFT", e, "RIGHT", 8, 0)
    local body = W.Text(pane, 11, C.dim)
    body:SetPoint("TOPLEFT", 0, -104)
    body:SetWidth(PAGE_W - 10)
    body:SetText(
        "|cffffd24aSolo test|r  One character, nothing is sent. Three sample items, six fake raiders answer or roll, and you are the loot master, a council member and a raider at once: answer in the first window, vote and award in the second. Awards show in History marked as test and are not saved.\n\n" ..
        "|cffffd24aLive test|r  Needs a group (you plus another account or a friend). Sends the sample items to the group for real: the other player gets the answer window, you get the council window. Awards are saved and shared with the other leaders, but tagged [test] and removable with Remove test awards.\n\n" ..
        "|cffffd24aWith two accounts|r  1) Put both in a group, both with this addon. 2) Council tab: tick the other account. 3) On the first account press Live test. 4) Answer on the second account, vote on both, award on the first. 5) Check History on both leader accounts, then try Undo. If both are guild rank 0 or 1 the history syncs; otherwise only the person who awarded sees it.\n\n" ..
        "|cffffd24aReal loot|r  Set the loot method to Master Looter, open a corpse, press Send items to raid in the popup. Or add items by hand: /yclc add [item link], then /yclc start.\n\n" ..
        "|cffffd24aCommands|r  /yclc test, /yclc test rolls, /yclc test live, /yclc fake, /yclc mode auto|council|rolls, /yclc council add|remove Name, /yclc sync, /yclc purge, /yclc status")
end

-- ------------------------------------------------------------------ page
local function build(page)
    lp.tabs = W.Segmented(page, 520, TABS, function() return lp.tab end, function(k) setTab(k) end)
    lp.tabs:SetPoint("TOPLEFT", 0, 0)
    lp.panes = {}
    for _, t in ipairs(TABS) do
        local pane = CreateFrame("Frame", nil, page)
        pane:SetPoint("TOPLEFT", 0, BODY_Y)
        pane:SetSize(PAGE_W, BODY_H - 44)
        lp.panes[t.key] = pane
        pane:SetShown(t.key == lp.tab)
    end
    buildSession(lp.panes.session)
    buildCouncil(lp.panes.council)
    buildHistory(lp.panes.history)
    buildGear(lp.panes.gear)
    buildTest(lp.panes.test)
end

function ns.RefreshLootMaster()
    if not lp.tabs then return end
    if lp.tab == "session" then refreshSession()
    elseif lp.tab == "council" then refreshCouncil()
    elseif lp.tab == "history" then refreshHistory()
    elseif lp.tab == "gear" then refreshGear() end
end

ns.RegisterPage({ key = "lootmaster", label = "YCLC", title = "YCLC: Yessir Corrupt Loot Council",
    sub = "Loot council or rolls for raid loot, with a loot history by day shared by ranks 0 and 1.", order = 87,
    build = build, refresh = function() ns.RefreshLootMaster() end })
