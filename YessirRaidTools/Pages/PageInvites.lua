-- PageInvites.lua: the "Invites" page: settings for whisper-keyword invites and a short activity log.
local addonName, ns = ...
local W = ns.W
local C = W.C
local PAGE_W = ns.PAGE_W

local inv = { lines = {} }
ns.ui.inv = inv

local function db() return ns.db or {} end

local function build(page)
    local inner = PAGE_W - 28
    local card = W.Card(page, "Whisper invites", PAGE_W, 336)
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

    local log = W.Card(page, "Recent activity", PAGE_W, 196)
    log:SetPoint("TOPLEFT", 0, -348)
    for i = 1, 8 do
        local fs = W.Text(log, 11, C.text)
        fs:SetPoint("TOPLEFT", 14, -34 - (i - 1) * 18)
        fs:SetWidth(PAGE_W - 28)
        inv.lines[i] = fs
    end
end

function ns.RefreshInvites()
    if not inv.master then return end
    local d = db()
    inv.master:Refresh() inv.mode:Refresh() inv.who:Refresh() inv.reply:Refresh() inv.notify:Refresh()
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
