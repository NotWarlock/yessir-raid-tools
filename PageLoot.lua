-- PageLoot.lua: the "Loot" page. History of drops plus the loot-to-chat options.
local addonName, ns = ...
local W = ns.W
local C = W.C
local PAGE_W, BODY_H = ns.PAGE_W, ns.BODY_H
local L = ns.Loot

local lp = { rows = {}, offset = 0 }
ns.ui.loot = lp
local ROWS = 14
local ROW_H = 24

local function build(page)
    local card = W.Card(page, "Loot history", PAGE_W, BODY_H)
    card:SetPoint("TOPLEFT", 0, 0)
    local inner = PAGE_W - 28

    local heads = { { "TIME", 0 }, { "PLAYER", 76 }, { "ITEM", 222 }, { "BOSS", 528 } }
    for _, h in ipairs(heads) do
        local t = W.Text(card, 10, C.dim)
        t:SetPoint("TOPLEFT", 14 + h[2], -32)
        t:SetText(h[1])
    end

    for i = 1, ROWS do
        local r = CreateFrame("Frame", nil, card)
        r:SetSize(inner, ROW_H)
        r:SetPoint("TOPLEFT", 14, -48 - (i - 1) * ROW_H)
        r.time = W.Text(r, 11, C.dim)
        r.time:SetPoint("LEFT", 0, 0)
        r.time:SetWidth(70)
        r.who = W.Text(r, 11, C.text)
        r.who:SetPoint("LEFT", 76, 0)
        r.who:SetWidth(140)
        r.item = W.Text(r, 11, C.text)
        r.item:SetPoint("LEFT", 222, 0)
        r.item:SetWidth(300)
        r.boss = W.Text(r, 11, C.dim)
        r.boss:SetPoint("LEFT", 528, 0)
        r.boss:SetWidth(inner - 534)
        lp.rows[i] = r
    end
    lp.empty = W.Text(card, 11, C.dim)
    lp.empty:SetPoint("TOPLEFT", 14, -60)
    lp.empty:SetText("No drops recorded yet. Items from group members show up here as they are looted.")
    card:EnableMouseWheel(true)
    card:SetScript("OnMouseWheel", function(_, delta)
        lp.offset = math.max(0, math.min(lp.offset - delta * 2, math.max(0, #L.List() - ROWS)))
        ns.RefreshLoot()
    end)

    local ROWS_END = 48 + ROWS * ROW_H
    local y0 = ROWS_END + 16
    lp.quality = W.Dropdown(card, 160, function() return (L.QUALITY_NAMES[L.MinQuality()] or "Epic") .. " and better" end, function()
        local items = {}
        for q = 1, 5 do items[#items + 1] = { key = q, label = L.QUALITY_NAMES[q] .. " and better" } end
        return { items = items, onPick = function(it) if ns.db then ns.db.lootMin = it.key end lp.quality:Refresh() end }
    end)
    lp.quality:SetPoint("TOPLEFT", 14, -y0)
    local ql = W.Text(card, 11, C.dim)
    ql:SetPoint("LEFT", lp.quality, "RIGHT", 10, 0)
    ql:SetText("Minimum quality to record")

    lp.chat = W.Toggle(card, "Post drops to chat", "Announces each recorded drop as it is looted.", inner,
        function() return L.ChatOn() end, function(v) if ns.db then ns.db.lootChat = v and true or false end end)
    lp.chat:SetPoint("TOPLEFT", 14, -(y0 + 40))
    lp.lead = W.Toggle(card, "Only when I am the raid leader", "Stops several people posting the same drop.", inner,
        function() return L.LeaderOnly() end, function(v) if ns.db then ns.db.lootChatLeader = v and true or false end end)
    lp.lead:SetPoint("TOPLEFT", 14, -(y0 + 82))

    lp.post = W.Button(card, "Post last boss's loot", 170, function() L.PostBoss() end, true)
    lp.post:SetPoint("BOTTOMLEFT", 14, 14)
    local pl = W.Text(card, 11, C.dim)
    pl:SetPoint("LEFT", lp.post, "RIGHT", 14, 0)
    pl:SetText("Post to")
    lp.dd = W.Dropdown(card, 140, function() return L.ChannelLabel(L.Channel()) end, function()
        local items = {}
        for _, c in ipairs(L.CHANNELS) do items[#items + 1] = { key = c.key, label = c.label } end
        return { items = items, onPick = function(it) if ns.db then ns.db.lootChannel = it.key end lp.dd:Refresh() end }
    end)
    lp.dd:SetPoint("LEFT", pl, "RIGHT", 8, 0)
    lp.clear = W.Button(card, "Clear history", 120, function()
        W.Confirm("Clear the whole loot history?", function() L.Clear() end)
    end)
    lp.clear:SetPoint("BOTTOMRIGHT", -14, 14)
end

function ns.RefreshLoot()
    if not lp.chat then return end
    local l = L.List()
    lp.empty:SetShown(#l == 0)
    for i = 1, ROWS do
        local r, e = lp.rows[i], l[i + lp.offset]
        if e then
            r:Show()
            r.time:SetText(date and date("%d %b %H:%M", e.t) or "")
            r.who:SetText(e.who or "")
            r.item:SetText((e.link or "") .. ((e.count or 1) > 1 and (" x" .. e.count) or ""))
            r.boss:SetText(e.boss or "")
        else
            r:Hide()
        end
    end
    lp.chat:Refresh() lp.lead:Refresh() lp.dd:Refresh() lp.quality:Refresh()
end

ns.RegisterPage({ key = "loot", label = "Loot", title = "Loot history", sub = "Who got what, and optional loot posts to chat.", order = 62,
    build = build, refresh = function() ns.RefreshLoot() end })
