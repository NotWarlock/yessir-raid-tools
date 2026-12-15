-- PageInvites.lua: the "Invites" page: settings for whisper-keyword invites and a short activity log.
local addonName, ns = ...
local W = ns.W
local C = W.C
local PAGE_W = ns.PAGE_W

local inv = { lines = {} }
ns.ui.inv = inv

local function db() return ns.db or {} end

local function build(outer)
    local area = W.ScrollArea(outer, PAGE_W, ns.BODY_H)
    area:SetPoint("TOPLEFT", 0, 0)
    local page = area.content
    local PW = PAGE_W - 12
    local inner = PW - 28
    local card = W.Card(page, "Whisper invites", PW, 380)
    card:SetPoint("TOPLEFT", 0, 0)

    inv.master = W.Toggle(card, "Invite people who whisper me a keyword",
        "Whoever you allow below, who whispers one of the keywords, is invited automatically.", inner,
        function() return db().inviteOn end,
        function(v) if ns.db then ns.db.inviteOn = v and true or false end end)
    inv.master:SetPoint("TOPLEFT", 14, -34)

    local l1 = W.Text(card, 12, C.text)
    l1:SetPoint("TOPLEFT", 14, -88)
    l1:SetText("Keywords (separate with commas)")
    inv.words = W.Input(card, 340, false)
    inv.words:SetPoint("TOPLEFT", 14, -108)
    inv.words.edit:SetScript("OnTextChanged", function(self)
        if ns.db then ns.db.inviteWords = self:GetText() end
    end)

    local l2 = W.Text(card, 12, C.text)
    l2:SetPoint("TOPLEFT", 376, -88)
    l2:SetText("A whisper counts when")
    inv.mode = W.Segmented(card, 310, {
        { key = "exact", label = "It is only the keyword" }, { key = "word", label = "It contains the keyword" },
    }, function() return db().inviteMode or "exact" end,
       function(k) if ns.db then ns.db.inviteMode = k end end)
    inv.mode:SetPoint("TOPLEFT", 376, -108)

    local l3 = W.Text(card, 12, C.text)
    l3:SetPoint("TOPLEFT", 14, -152)
    l3:SetText("Who can invite themselves")
    inv.who = W.Segmented(card, inner, {
        { key = "guild", label = "Guild members and friends" }, { key = "any", label = "Anyone" },
        { key = "plan", label = "Players in the selected raid plan" },
    }, function() return db().inviteWho or "guild" end,
       function(k) if ns.db then ns.db.inviteWho = k end end)
    inv.who:SetPoint("TOPLEFT", 14, -172)

    local l4 = W.Text(card, 12, C.text)
    l4:SetPoint("TOPLEFT", 14, -216)
    l4:SetText("Stop inviting when the group has")
    inv.max = W.Input(card, 56, true)
    inv.max:SetPoint("LEFT", l4, "RIGHT", 12, 0)
    inv.max.edit:SetMaxLetters(2)
    inv.max.edit:SetScript("OnTextChanged", function(self)
        local v = tonumber(self:GetText())
        if v and v >= 1 and v <= 40 and ns.db then ns.db.inviteMax = v end
    end)
    local l5 = W.Text(card, 12, C.dim)
    l5:SetPoint("LEFT", inv.max, "RIGHT", 10, 0)
    l5:SetText("players (1 to 40)")

    inv.reply = W.Toggle(card, "Whisper back when the group is full", "A short \"Sorry, the group is full.\" reply.", inner,
        function() return db().inviteReply end,
        function(v) if ns.db then ns.db.inviteReply = v and true or false end end)
    inv.reply:SetPoint("TOPLEFT", 14, -246)
    inv.notify = W.Toggle(card, "Show a chat message for every invite or refusal", "Handy while you test your keywords.", inner,
        function() return db().inviteNotify end,
        function(v) if ns.db then ns.db.inviteNotify = v and true or false end end)
    inv.notify:SetPoint("TOPLEFT", 14, -290)
    inv.requests = W.Toggle(card, "Accept \"request to join group\" from allowed players",
        "When somebody asks to join your group instead of whispering a keyword, they are accepted by the same rules as above.", inner,
        function() return db().inviteRequests end,
        function(v) if ns.db then ns.db.inviteRequests = v and true or false end end)
    inv.requests:SetPoint("TOPLEFT", 14, -334)

    -- auto-promote
    local pc = W.Card(page, "Promote to assistant", PW, 322)
    pc:SetPoint("TOPLEFT", 0, -392)
    inv.promote = W.Toggle(pc, "Promote these players to assistant when they are in my raid",
        "Only works while you are the raid leader. Somebody you demote yourself is left alone until you reload.", inner,
        function() return db().promoteOn end,
        function(v) if ns.db then ns.db.promoteOn = v and true or false if v and ns.Promote then ns.Promote.Check() end end end)
    inv.promote:SetPoint("TOPLEFT", 14, -34)
    local pl = W.Text(pc, 12, C.text)
    pl:SetPoint("TOPLEFT", 14, -88)
    pl:SetText("Names (separate with commas, first name or first and last)")
    inv.pnames = W.Input(pc, inner, false)
    inv.pnames:SetPoint("TOPLEFT", 14, -108)
    inv.pnames.edit:SetScript("OnTextChanged", function(self)
        if ns.db then ns.db.promoteNames = self:GetText() end
    end)
    local rl = W.Text(pc, 12, C.text)
    rl:SetPoint("TOPLEFT", 14, -152)
    rl:SetText("Guild ranks that are promoted too")
    inv.rankNote = W.Text(pc, 10, C.dim)
    inv.rankNote:SetPoint("TOPLEFT", 14, -172)
    inv.rankNote:SetWidth(inner)
    inv.rankBtns = {}
    local bw = math.floor((inner - 4 * 8) / 5)
    for i = 1, 10 do
        local b = W.Button(pc, "", bw, function()
            if not ns.db then return end
            ns.db.promoteRanks = ns.db.promoteRanks or {}
            ns.db.promoteRanks[i] = (not ns.db.promoteRanks[i]) or nil
            ns.RefreshInvites()
            if ns.Promote then ns.Promote.Check() end
        end)
        b:SetPoint("TOPLEFT", 14 + ((i - 1) % 5) * (bw + 8), -198 - math.floor((i - 1) / 5) * 32)
        b:Hide()
        inv.rankBtns[i] = b
    end
    inv.demote = W.Button(pc, "Demote all assistants", 190, function()
        W.Confirm("Demote every assistant in the raid?", function() if ns.Promote then ns.Promote.DemoteAll() end end)
    end)
    inv.demote:SetPoint("TOPLEFT", 14, -274)

    local log = W.Card(page, "Recent activity", PW, 196)
    log:SetPoint("TOPLEFT", 0, -726)
    area:SetContentHeight(726 + 196 + 12)
    for i = 1, 8 do
        local fs = W.Text(log, 11, C.text)
        fs:SetPoint("TOPLEFT", 14, -34 - (i - 1) * 18)
        fs:SetWidth(PW - 28)
        inv.lines[i] = fs
    end
end

function ns.RefreshInvites()
    if not inv.master then return end
    local d = db()
    inv.master:Refresh() inv.mode:Refresh() inv.who:Refresh() inv.reply:Refresh() inv.notify:Refresh() inv.requests:Refresh()
    inv.promote:Refresh()
    if inv.pnames.edit:GetText() ~= (d.promoteNames or "") then inv.pnames.edit:SetText(d.promoteNames or "") end
    local ranks = ns.Promote and ns.Promote.RankNames() or {}
    inv.rankNote:SetText(#ranks == 0 and "Not in a guild (or the guild list has not loaded yet). Names above still work." or "Click a rank to switch it on or off. [x] means promoted.")
    for i, b in ipairs(inv.rankBtns) do
        if ranks[i] then
            local on = d.promoteRanks and d.promoteRanks[i]
            b.text:SetText((on and "[x] " or "[ ] ") .. ranks[i])
            b:Show()
        else
            b:Hide()
        end
    end
    if inv.words.edit:GetText() ~= (d.inviteWords or "") then inv.words.edit:SetText(d.inviteWords or "") end
    if inv.max.edit:GetText() ~= tostring(d.inviteMax or 40) then inv.max.edit:SetText(tostring(d.inviteMax or 40)) end
    for i = 1, 8 do
        local e = ns.inviteLog[i]
        if e then
            if e.ok then
                inv.lines[i]:SetText(string.format("|cff8c919c%s|r  |cff40d973invited|r  %s  |cff8c919c\"%s\"%s|r", e.t, e.name, e.word, e.note and (", " .. e.note) or ""))
            else
                inv.lines[i]:SetText(string.format("|cff8c919c%s|r  |cfff25252refused|r  %s  |cff8c919c%s|r", e.t, e.name, e.note or ""))
            end
        else
            inv.lines[i]:SetText(i == 1 and "|cff8c919cNothing yet. Whispers that match a keyword will show up here.|r" or "")
        end
    end
end

ns.RegisterPage({ key = "invites", label = "Invites", title = "Whisper invites", sub = "Let people whisper a keyword to get invited.", order = 50,
    build = build, refresh = function() ns.RefreshInvites() end })
