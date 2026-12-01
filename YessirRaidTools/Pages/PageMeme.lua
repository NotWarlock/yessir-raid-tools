-- PageMeme.lua: the "Meme" page. A joke: random picks from your group, posted to chat.
local addonName, ns = ...
local W = ns.W
local C = W.C
local PAGE_W, BODY_H = ns.PAGE_W, ns.BODY_H
local M = ns.Meme

local mp = {}
ns.ui.meme = mp

local ROWS = 10
local ROW_H = 24
local CUSTOM_ROWS = 10
local TABS = {
    { key = "virgin",  label = "Virgin tracker" },
    { key = "dong",    label = "Dong meters" },
    { key = "dongboard", label = "Dong board" },
    { key = "dongavg", label = "Dong averages" },
    { key = "deaths",  label = "Guild deaths" },
    { key = "roasts",  label = "Custom lines" },
    { key = "board",   label = "Leaderboard" },
    { key = "rate",    label = "Deaths/hr" },
}

local function build(page)
    -- one scrolling area per tab, so no single list gets too long
    mp.areas = {}
    for _, t in ipairs(TABS) do
        local a = W.ScrollArea(page, PAGE_W, BODY_H - 44)
        a:SetPoint("TOPLEFT", 0, -44)
        a:Hide()
        mp.areas[t.key] = a
    end
    local function showTab(key)
        for k, a in pairs(mp.areas) do if k == key then a:Show() else a:Hide() end end
        if ns.db then ns.db.memeTab = key end
    end
    mp.tabs = W.Segmented(page, 744, TABS,
        function() return (ns.db and ns.db.memeTab) or "virgin" end,
        function(k) showTab(k) end)
    mp.tabs:SetPoint("TOPLEFT", 0, 0)
    mp.showTab = showTab
    local CW = PAGE_W - 12
    local inner = CW - 28
    local card = W.Card(mp.areas.virgin.content, "Virgin tracker", CW, 396)
    card:SetPoint("TOPLEFT", 0, 0)
    local help = W.Text(card, 10, C.dim)
    help:SetPoint("TOPLEFT", 14, -32)
    help:SetWidth(inner)
    help:SetText("A joke. Compares everyone's /played time across the whole guild (shared by the addon) and lists EVERY virgin, not just your group. Only players running Yessir Raid Tools can be scanned. Use it with people who are in on it.")

    mp.rule = W.Text(card, 11, C.text)
    mp.rule:SetPoint("TOPLEFT", 14, -68)
    mp.rule:SetWidth(inner)
    mp.rule:SetJustifyV("TOP")

    local cl = W.Text(card, 12, C.text)
    cl:SetPoint("TOPLEFT", 14, -118)
    cl:SetText("Post in")
    mp.dd = W.Dropdown(card, 170, function() return M.ChannelLabel(M.Channel()) end, function()
        local items = {}
        for _, c in ipairs(M.CHANNELS) do items[#items + 1] = { key = c.key, label = c.label } end
        return { items = items, onPick = function(it)
            if ns.db then ns.db.memeChannel = it.key end
            mp.dd:Refresh()
        end }
    end)
    mp.dd:SetPoint("TOPLEFT", 90, -114)

    mp.self = W.Toggle(card, "Include me in the draw", "Off = you cannot be picked.", inner,
        function() return M.IncludeSelf() end,
        function(v) if ns.db then ns.db.memeSelf = v and true or false end end)
    mp.self:SetPoint("TOPLEFT", 14, -152)

    mp.virg = W.Toggle(card, "Answer !virg in guild chat", "When anyone types !virg, one addon posts the list. The whole guild shares a 4 hour cooldown, so it cannot be spammed.", inner,
        function() return M.VirgOn() end, function(v) if ns.db then ns.db.memeVirgChat = v and true or false end end)
    mp.virg:SetPoint("TOPLEFT", 14, -200)

    mp.preview = W.Button(card, "Roll (only show me)", 170, function() M.Roll(false) end)
    mp.preview:SetPoint("TOPLEFT", 14, -266)
    mp.post = W.Button(card, "Roll and post", 150, function() M.Roll(true) end, true)
    mp.post:SetPoint("LEFT", mp.preview, "RIGHT", 8, 0)

    mp.out = W.Text(card, 11, C.text)
    mp.out:SetPoint("TOPLEFT", 14, -306)
    mp.out:SetWidth(inner)
    mp.out:SetJustifyV("TOP")

    -- ---------------------------------------------------------------- #dong
    local gc = W.Card(mp.areas.dong.content, "Dong meters", CW, 160)
    gc:SetPoint("TOPLEFT", 0, 0)
    local gh = W.Text(gc, 10, C.dim)
    gh:SetPoint("TOPLEFT", 14, -32)
    gh:SetWidth(inner)
    gh:SetText("When someone types only #dong in guild chat, one player's addon answers as the inspector with that person's length and girth in one message. #longdong gives just the length (0.1mm to 14 inches) and #widewang just the girth. Everyone is up for a new size, from a new inspector, every hour.")
    mp.dong = W.Toggle(gc, "Answer #dong, #longdong and #widewang in guild chat", "Off = your addon never answers them.", inner,
        function() return M.DongOn() end, function(v) if ns.db then ns.db.memeDong = v and true or false end end)
    mp.dong:SetPoint("TOPLEFT", 14, -72)
    mp.flash67 = W.Toggle(gc, "Show the 67 clip when someone rolls a 67", "Off = no popup and no sound. Everything else still works.", inner,
        function() return M.FlashOn() end, function(v) if ns.db then ns.db.meme67 = v and true or false end end)
    mp.flash67:SetPoint("TOPLEFT", 14, -114)

    -- ---------------------------------------------------------------- dong board
    local DROWS = 12
    local dbc = W.Card(mp.areas.dongboard.content, "Dong leaderboard", CW, 60 + DROWS * ROW_H + 50)
    dbc:SetPoint("TOPLEFT", 0, 0)
    mp.dRows = {}
    for _, h in ipairs({ { "#", 0 }, { "PLAYER", 30 }, { "MEGA DONG", 250 }, { "MICRO DONG", 370 }, { "67 DONG", 500 } }) do
        local t = W.Text(dbc, 10, C.dim)
        t:SetPoint("TOPLEFT", 14 + h[2], -32)
        t:SetText(h[1])
    end
    for i = 1, DROWS do
        local r = CreateFrame("Frame", nil, dbc)
        r:SetSize(inner, ROW_H)
        r:SetPoint("TOPLEFT", 14, -48 - (i - 1) * ROW_H)
        r.rank = W.Text(r, 11, C.dim)
        r.rank:SetPoint("LEFT", 0, 0)
        r.who = W.Text(r, 11, C.text)
        r.who:SetPoint("LEFT", 30, 0)
        r.who:SetWidth(210)
        r.mega = W.Text(r, 11, C.text)
        r.mega:SetPoint("LEFT", 250, 0)
        r.micro = W.Text(r, 11, C.text)
        r.micro:SetPoint("LEFT", 370, 0)
        r.s67 = W.Text(r, 11, C.text)
        r.s67:SetPoint("LEFT", 500, 0)
        mp.dRows[i] = r
    end
    mp.dEmpty = W.Text(dbc, 11, C.dim)
    mp.dEmpty:SetPoint("TOPLEFT", 14, -52)
    mp.dEmpty:SetWidth(inner)
    mp.dEmpty:SetText("Nobody has hit a rare dong yet. Rare results show up here when the guild's #dong answers contain one.")
    mp.dReset = W.Button(dbc, "Reset dong board", 150, function()
        W.Confirm("Clear the dong leaderboard?", function() M.DongReset() end)
    end)
    mp.dReset:SetPoint("BOTTOMRIGHT", -14, 12)
    mp.areas.dongboard:SetContentHeight(60 + DROWS * ROW_H + 50 + 8)

    -- ---------------------------------------------------------------- dong averages
    local AROWS = 12
    mp.aSort = "len"
    local ac = W.Card(mp.areas.dongavg.content, "Dong averages", CW, 96 + AROWS * ROW_H + 50)
    ac:SetPoint("TOPLEFT", 0, 0)
    local asub = W.Text(ac, 10, C.dim)
    asub:SetPoint("TOPLEFT", 14, -30)
    asub:SetWidth(inner)
    asub:SetText("Every #dong, #longdong and #widewang result the guild has seen, averaged per person. Shared between addons, so it fills in when you log in.")
    mp.aSortBtn = W.Segmented(ac, 220, { { key = "len", label = "Sort by length" }, { key = "gir", label = "Sort by girth" } },
        function() return mp.aSort end, function(v) mp.aSort = v if ns.RefreshMeme then ns.RefreshMeme() end end)
    mp.aSortBtn:SetPoint("TOPLEFT", 14, -52)
    for _, h in ipairs({ { "#", 0 }, { "PLAYER", 30 }, { "AVG LENGTH", 250 }, { "AVG GIRTH", 370 }, { "DONGS", 500 } }) do
        local t = W.Text(ac, 10, C.dim)
        t:SetPoint("TOPLEFT", 14 + h[2], -84)
        t:SetText(h[1])
    end
    mp.aRows = {}
    for i = 1, AROWS do
        local r = CreateFrame("Frame", nil, ac)
        r:SetSize(inner, ROW_H)
        r:SetPoint("TOPLEFT", 14, -100 - (i - 1) * ROW_H)
        r.rank = W.Text(r, 11, C.dim)
        r.rank:SetPoint("LEFT", 0, 0)
        r.who = W.Text(r, 11, C.text)
        r.who:SetPoint("LEFT", 30, 0)
        r.who:SetWidth(210)
        r.len = W.Text(r, 11, C.text)
        r.len:SetPoint("LEFT", 250, 0)
        r.gir = W.Text(r, 11, C.text)
        r.gir:SetPoint("LEFT", 370, 0)
        r.n = W.Text(r, 11, C.dim)
        r.n:SetPoint("LEFT", 500, 0)
        mp.aRows[i] = r
    end
    mp.aEmpty = W.Text(ac, 11, C.dim)
    mp.aEmpty:SetPoint("TOPLEFT", 14, -104)
    mp.aEmpty:SetWidth(inner)
    mp.aEmpty:SetText("No measurements yet. Type #dong in guild chat, or press Sync with guild to ask other addons for their data.")
    mp.aSync = W.Button(ac, "Sync with guild", 130, function()
        if M.AskAverages(false) then ns.Print("Asked the guild for dong data. Rows appear here as addons answer.") else ns.Print("Please wait a minute between syncs.") end
    end)
    mp.aSync:SetPoint("BOTTOMLEFT", 14, 12)
    mp.aReset = W.Button(ac, "Reset averages", 130, function()
        W.Confirm("Clear the dong averages?", function() M.AvgReset() end)
    end)
    mp.aReset:SetPoint("BOTTOMRIGHT", -14, 12)
    mp.areas.dongavg:SetContentHeight(96 + AROWS * ROW_H + 50 + 8)

    -- ---------------------------------------------------------------- guild deaths
    local D = ns.Deaths
    local dc = W.Card(mp.areas.deaths.content, "Guild deaths", CW, 444)
    dc:SetPoint("TOPLEFT", 0, 0)
    local dh = W.Text(dc, 10, C.dim)
    dh:SetPoint("TOPLEFT", 14, -32)
    dh:SetWidth(inner)
    dh:SetText("Everyone running Yessir Raid Tools in your guild announces their own death to the others. You get a chat line and a sound, and the leaderboard below shows everyone's total deaths from the Statistics page.")
    mp.dOn = W.Toggle(dc, "Announce guild deaths", "Shows a line in your chat window whenever a guild member with the addon dies.", inner,
        function() return D.On() end, function(v) if ns.db then ns.db.deathOn = v and true or false end end)
    mp.dOn:SetPoint("TOPLEFT", 14, -62)
    mp.dSound = W.Toggle(dc, "Play the sound", "Plays \"oh no\" on every death. Pick how loud with Sound Level below.", inner,
        function() return D.SoundOn() end, function(v) if ns.db then ns.db.deathSound = v and true or false end end)
    mp.dSound:SetPoint("TOPLEFT", 14, -104)
    mp.dChat = W.Toggle(dc, "Show a line in my chat", "Prints who died, where, and the death number. Off keeps the chat window clean.", inner,
        function() return D.ChatOn() end, function(v) if ns.db then ns.db.deathChat = v and true or false end end)
    mp.dChat:SetPoint("TOPLEFT", 14, -146)
    mp.dPost = W.Toggle(dc, "Post to guild chat", "Roasts or condoles in guild chat. On by default; others skip deaths that were already posted.", inner,
        function() return D.PostOn() end, function(v) if ns.db then ns.db.deathPost = v and true or false end end)
    mp.dPost:SetPoint("TOPLEFT", 14, -188)
    local sl = W.Text(dc, 12, C.text)
    sl:SetPoint("TOPLEFT", 14, -236)
    sl:SetText("Guild chat tone")
    mp.dStyle = W.Dropdown(dc, 190, function() return D.StyleLabel(D.Style()) end, function()
        local items = {}
        for _, c in ipairs(D.STYLES) do items[#items + 1] = { key = c.key, label = c.label } end
        return { items = items, onPick = function(it) if ns.db then ns.db.deathStyle = it.key end mp.dStyle:Refresh() end }
    end)
    mp.dStyle:SetPoint("TOPLEFT", 130, -232)
    local snl = W.Text(dc, 12, C.text)
    snl:SetPoint("TOPLEFT", 14, -280)
    snl:SetText("Sound Level")
    mp.dFile = W.Dropdown(dc, 230, function() return D.SoundLabel(D.SoundKey()) end, function()
        local items = {}
        for _, c in ipairs(D.SOUNDS) do items[#items + 1] = { key = c.key, label = c.label } end
        return { items = items, onPick = function(it)
            if ns.db then ns.db.deathSoundFile = it.key end
            mp.dFile:Refresh()
            D.PlaySound(true)
        end }
    end)
    mp.dFile:SetPoint("TOPLEFT", 130, -276)
    mp.dPlay = W.Button(dc, "Play", 80, function() D.PlaySound(true) end)
    mp.dPlay:SetPoint("LEFT", mp.dFile, "RIGHT", 8, 0)
    local scl = W.Text(dc, 12, C.text)
    scl:SetPoint("TOPLEFT", 14, -322)
    scl:SetText("Sound channel")
    mp.dChan = W.Dropdown(dc, 230, function() return ns.SoundChannelLabel(ns.SoundChannel()) end, function()
        local items = {}
        for _, c in ipairs(ns.SOUND_CHANNELS) do items[#items + 1] = { key = c.key, label = c.label } end
        return { items = items, onPick = function(it)
            if ns.db then ns.db.soundChannel = it.key end
            mp.dChan:Refresh()
            D.PlaySound(true)
        end }
    end)
    mp.dChan:SetPoint("TOPLEFT", 130, -318)
    local scn = W.Text(dc, 10, C.dim)
    scn:SetPoint("LEFT", mp.dChan, "RIGHT", 8, 0)
    scn:SetWidth(inner - 380)
    scn:SetText("For all YRT sounds. Master ignores your Sound Effects and Music sliders.")
    mp.dTest = W.Button(dc, "Test the announcement", 190, function() D.Test() end)
    mp.dTest:SetPoint("TOPLEFT", 14, -356)
    mp.dBoard = W.Button(dc, "Post leaderboard to guild", 200, function() D.PostBoard() end, true)
    mp.dBoard:SetPoint("LEFT", mp.dTest, "RIGHT", 8, 0)
    local dn = W.Text(dc, 10, C.dim)
    dn:SetPoint("TOPLEFT", 14, -394)
    dn:SetWidth(inner)
    dn:SetText("Only players with the addon appear. The last death place and time stay on each row. During a boss fight the message waits until the fight is over.")

    -- ---------------------------------------------------------------- custom lines
    local cc = W.Card(mp.areas.roasts.content, "Custom roasts and condolences", CW, 420)
    cc:SetPoint("TOPLEFT", 0, 0)
    local ch = W.Text(cc, 10, C.dim)
    ch:SetPoint("TOPLEFT", 14, -32)
    ch:SetWidth(inner)
    ch:SetText("Add your own lines for the guild chat posts. {name} is the player, {n} their death number. Fill in \"Only for\" to make a line for one player only; it is then used most of the time when that player dies.")
    mp.cText = W.Input(cc, inner, false)
    mp.cText:SetPoint("TOPLEFT", 14, -68)
    mp.cText.edit:SetMaxLetters(200)
    local wl = W.Text(cc, 12, C.text)
    wl:SetPoint("TOPLEFT", 14, -108)
    wl:SetText("Only for")
    mp.cWho = W.Input(cc, 150, false)
    mp.cWho:SetPoint("TOPLEFT", 80, -102)
    local function addLine(kind)
        local ok, err = D.AddCustom(kind, mp.cText.edit:GetText(), mp.cWho.edit:GetText())
        if ok then
            mp.cText.edit:SetText("") mp.cWho.edit:SetText("")
            mp.cMsg:SetText("Added.")
        else
            mp.cMsg:SetText(err or "Could not add that.")
        end
    end
    mp.cRoast = W.Button(cc, "Add as roast", 120, function() addLine("ROAST") end, true)
    mp.cRoast:SetPoint("LEFT", mp.cWho, "RIGHT", 12, 0)
    mp.cSym = W.Button(cc, "Add as condolence", 150, function() addLine("SYMPATHY") end)
    mp.cSym:SetPoint("LEFT", mp.cRoast, "RIGHT", 8, 0)
    mp.cMsg = W.Text(cc, 10, C.dim)
    mp.cMsg:SetPoint("TOPLEFT", 14, -138)
    mp.cMsg:SetWidth(inner)
    mp.cRows = {}
    for i = 1, CUSTOM_ROWS do
        local r = CreateFrame("Frame", nil, cc)
        r:SetSize(inner, ROW_H)
        r:SetPoint("TOPLEFT", 14, -160 - (i - 1) * ROW_H)
        r.tag = W.Text(r, 10, C.dim)
        r.tag:SetPoint("LEFT", 0, 0)
        r.tag:SetWidth(86)
        r.text = W.Text(r, 11, C.text)
        r.text:SetPoint("LEFT", 90, 0)
        r.text:SetWidth(inner - 90 - 80)
        if r.text.SetWordWrap then r.text:SetWordWrap(false) end
        r.del = W.Button(r, "Remove", 70, function() D.RemoveCustom(r.idx) end)
        r.del:SetPoint("RIGHT", 0, 0)
        mp.cRows[i] = r
    end
    mp.cEmpty = W.Text(cc, 11, C.dim)
    mp.cEmpty:SetPoint("TOPLEFT", 14, -164)
    mp.cEmpty:SetText("No custom lines yet.")

    -- ---------------------------------------------------------------- leaderboard
    local lb = W.Card(mp.areas.board.content, "Deaths leaderboard", CW, 60 + ROWS * ROW_H + 50)
    lb:SetPoint("TOPLEFT", 0, 0)
    mp.rows = {}
    for _, h in ipairs({ { "#", 0 }, { "PLAYER", 30 }, { "DEATHS", 230 }, { "LAST DEATH", 310 } }) do
        local t = W.Text(lb, 10, C.dim)
        t:SetPoint("TOPLEFT", 14 + h[2], -32)
        t:SetText(h[1])
    end
    mp.lb, mp.lbInner = lb, inner
    mp.makeRow = function(i)
        local r = CreateFrame("Frame", nil, lb)
        r:SetSize(inner, ROW_H)
        r:SetPoint("TOPLEFT", 14, -48 - (i - 1) * ROW_H)
        r.rank = W.Text(r, 11, C.dim)
        r.rank:SetPoint("LEFT", 0, 0)
        r.who = W.Text(r, 11, C.text)
        r.who:SetPoint("LEFT", 30, 0)
        r.who:SetWidth(190)
        r.n = W.Text(r, 11, C.text)
        r.n:SetPoint("LEFT", 230, 0)
        r.last = W.Text(r, 11, C.dim)
        r.last:SetPoint("LEFT", 310, 0)
        r.last:SetWidth(inner - 316)
        mp.rows[i] = r
        return r
    end
    for i = 1, ROWS do mp.makeRow(i) end
    mp.empty = W.Text(lb, 11, C.dim)
    mp.empty:SetPoint("TOPLEFT", 14, -52)
    mp.empty:SetText("No deaths recorded yet. They show up here as guild members die.")
    mp.reset = W.Button(lb, "Reset leaderboard", 150, function()
        W.Confirm("Clear the deaths leaderboard?", function() D.Reset() end)
    end)
    mp.reset:SetPoint("BOTTOMRIGHT", -14, 12)
    -- ---------------------------------------------------------------- deaths per hour
    local rc = W.Card(mp.areas.rate.content, "Deaths per hour", CW, 60 + ROWS * ROW_H + 70)
    rc:SetPoint("TOPLEFT", 0, 0)
    mp.rc, mp.rInner = rc, inner
    mp.rRows = {}
    for _, h in ipairs({ { "#", 0 }, { "PLAYER", 30 }, { "DEATHS / HOUR", 230 }, { "DEATHS", 340 }, { "PLAYED", 420 } }) do
        local t = W.Text(rc, 10, C.dim)
        t:SetPoint("TOPLEFT", 14 + h[2], -32)
        t:SetText(h[1])
    end
    mp.makeRateRow = function(i)
        local r = CreateFrame("Frame", nil, rc)
        r:SetSize(inner, ROW_H)
        r:SetPoint("TOPLEFT", 14, -48 - (i - 1) * ROW_H)
        r.rank = W.Text(r, 11, C.dim)
        r.rank:SetPoint("LEFT", 0, 0)
        r.who = W.Text(r, 11, C.text)
        r.who:SetPoint("LEFT", 30, 0)
        r.who:SetWidth(190)
        r.rate = W.Text(r, 11, C.text)
        r.rate:SetPoint("LEFT", 230, 0)
        r.n = W.Text(r, 11, C.text)
        r.n:SetPoint("LEFT", 340, 0)
        r.hrs = W.Text(r, 11, C.dim)
        r.hrs:SetPoint("LEFT", 420, 0)
        mp.rRows[i] = r
        return r
    end
    for i = 1, ROWS do mp.makeRateRow(i) end
    mp.rEmpty = W.Text(rc, 11, C.dim)
    mp.rEmpty:SetPoint("TOPLEFT", 14, -52)
    mp.rEmpty:SetWidth(inner)
    mp.rEmpty:SetText("Nothing yet. This needs a player's death total and their /played time, both shared by the addon. Players under 1 hour played are skipped.")
    mp.rNote = W.Text(rc, 10, C.dim)
    mp.rNote:SetPoint("BOTTOMLEFT", 14, 12)
    mp.rNote:SetWidth(inner)

    mp.areas.virgin:SetContentHeight(396 + 8)
    mp.areas.dong:SetContentHeight(160 + 8)
    mp.areas.deaths:SetContentHeight(444 + 8)
    mp.areas.roasts:SetContentHeight(420 + 8)
    mp.areas.board:SetContentHeight(60 + ROWS * ROW_H + 50 + 8)
    mp.areas.rate:SetContentHeight(60 + ROWS * ROW_H + 70 + 8)
    showTab((ns.db and ns.db.memeTab) or "virgin")
    mp.tabs:Refresh()
end

function ns.RefreshMeme()
    if not mp.rule then return end
    mp.tabs:Refresh()
    mp.rule:SetText(M.RuleText())
    mp.dong:Refresh() mp.virg:Refresh() mp.flash67:Refresh() mp.dd:Refresh() mp.self:Refresh()
    mp.out:SetText(M.last and table.concat(M.last, "\n") or "")
    local D = ns.Deaths
    local cl = D.CustomList()
    mp.cEmpty:SetShown(#cl == 0)
    for i = 1, CUSTOM_ROWS do
        local r, e = mp.cRows[i], cl[i]
        if e then
            r:Show()
            r.idx = i
            r.tag:SetText((e.kind == "ROAST" and "Roast" or "Condolence") .. (e.who and (" - " .. e.who) or ""))
            r.text:SetText(e.text)
        else
            r:Hide()
        end
    end
    local atop = M.AvgTop(mp.aSort, #mp.aRows)
    mp.aEmpty:SetShown(#atop == 0)
    mp.aSortBtn:Refresh()
    for i = 1, #mp.aRows do
        local r, e = mp.aRows[i], atop[i]
        if e then
            r:Show()
            r.rank:SetText(tostring(i))
            r.who:SetText(ns.Deaths.Colored(e.name, (ns.db and ns.db.played and ns.db.played[e.key] and ns.db.played[e.key].class) or nil))
            r.len:SetText(e.avgLen and (e.avgLen < 0.3 and string.format("%.1f mm", e.avgLen * 25.4) or string.format("%.2f in", e.avgLen)) or "-")
            r.gir:SetText(e.avgGir and string.format("%.2f in", e.avgGir) or "-")
            r.n:SetText(tostring(math.max(e.nL, e.nG)))
        else
            r:Hide()
        end
    end
    local dtop = M.DongTop(#mp.dRows)
    mp.dEmpty:SetShown(#dtop == 0)
    local pl = ns.db and ns.db.played or {}
    for i = 1, #mp.dRows do
        local r, e = mp.dRows[i], dtop[i]
        if e then
            r:Show()
            r.rank:SetText(tostring(i))
            r.who:SetText(ns.Deaths.Colored(e.name, pl[e.key] and pl[e.key].class))
            r.mega:SetText(tostring(e.mega))
            r.micro:SetText(tostring(e.micro))
            r.s67:SetText(tostring(e.s67))
        else
            r:Hide()
        end
    end
    local rtop, noTime = M.DeathRateTop()
    mp.rEmpty:SetShown(#rtop == 0)
    for i = #mp.rRows + 1, #rtop do mp.makeRateRow(i) end
    local rshown = math.max(ROWS, #rtop)
    local rh = 60 + rshown * ROW_H + 70
    mp.rc:SetHeight(rh)
    mp.areas.rate:SetContentHeight(rh + 8)
    mp.rNote:SetText(noTime > 0 and (noTime .. " players have deaths but no /played time (or under 1 hour) yet, so they are not ranked.") or "Deaths on the statistics page (battlegrounds not counted) divided by /played hours.")
    for i = 1, math.max(ROWS, #mp.rRows) do
        local r, e = mp.rRows[i], rtop[i]
        if not r then break end
        if e then
            r:Show()
            r.rank:SetText(tostring(i))
            r.who:SetText(D.Colored(e.name or "?", e.class))
            r.rate:SetText(string.format("%.2f", e.rate))
            r.n:SetText(tostring(e.total))
            r.hrs:SetText(string.format("%dh", math.floor(e.hours + 0.5)))
        else
            r:Hide()
        end
    end
    mp.dChan:Refresh() mp.dOn:Refresh() mp.dSound:Refresh() mp.dChat:Refresh() mp.dPost:Refresh() mp.dStyle:Refresh() mp.dFile:Refresh()
    local top = D.Top()
    mp.empty:SetShown(#top == 0)
    for i = #mp.rows + 1, #top do mp.makeRow(i) end
    local shown = math.max(ROWS, #top)
    local h = 60 + shown * ROW_H + 50
    mp.lb:SetHeight(h)
    mp.areas.board:SetContentHeight(h + 8)
    for i = 1, math.max(ROWS, #mp.rows) do
        local r, e = mp.rows[i], top[i]
        if not r then break end
        if e then
            r:Show()
            r.rank:SetText(tostring(i))
            r.who:SetText(D.Colored(e.name or "?", e.class))
            r.n:SetText(tostring(D.Total(e)))
            local when = (date and e.t and e.t > 0) and date("%d %b %H:%M", e.t) or ""
            r.last:SetText((e.zone and e.zone ~= "" and (e.zone .. "  ") or "") .. when)
        else
            r:Hide()
        end
    end
end

ns.RegisterPage({ key = "meme", label = "Meme", title = "Meme", sub = "Virgin tracker, dong meters, dong board, guild deaths and deaths per hour.", order = 130,
    build = build, refresh = function() ns.RefreshMeme() end })
