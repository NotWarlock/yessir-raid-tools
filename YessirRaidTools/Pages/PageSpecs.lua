-- PageSpecs.lua: "Guild specs" (guild leadership). The roster with level, rank, main and secondary spec.
local addonName, ns = ...
local W = ns.W
local C = W.C
local PAGE_W, BODY_H = ns.PAGE_W, ns.BODY_H
local S = ns.Specs

local sp = { rows = {} }
ns.ui.specs = sp
local ROW_H = 24
local COLS = { name = 0, level = 190, rank = 232, main = 352, sec = 532, src = 690 }

local function classHex(class)
    local cc = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    if not cc then return "|cffffffff" end
    return string.format("|cff%02x%02x%02x", math.floor(cc.r * 255 + 0.5), math.floor(cc.g * 255 + 0.5), math.floor(cc.b * 255 + 0.5))
end

local function age(t)
    local d = (time and time() or 0) - (t or 0)
    if d < 90 then return "now" end
    if d < 5400 then return math.floor(d / 60 + 0.5) .. "m" end
    if d < 129600 then return math.floor(d / 3600 + 0.5) .. "h" end
    return math.floor(d / 86400 + 0.5) .. "d"
end

local function minLevel()
    return tonumber(sp.level and sp.level.edit:GetText()) or 1
end

local function makeRow(i)
    local r = CreateFrame("Frame", nil, sp.list.content)
    r:SetSize(PAGE_W - 12, ROW_H)
    r:SetPoint("TOPLEFT", 0, -(i - 1) * ROW_H)
    r.name = W.Text(r, 11, C.text)
    r.name:SetPoint("LEFT", COLS.name + 4, 0)
    r.name:SetWidth(180)
    r.level = W.Text(r, 11, C.text)
    r.level:SetPoint("LEFT", COLS.level, 0)
    r.rank = W.Text(r, 11, C.text)
    r.rank:SetPoint("LEFT", COLS.rank, 0)
    r.rank:SetWidth(112)
    r.main = W.Text(r, 11, C.text)
    r.main:SetPoint("LEFT", COLS.main, 0)
    r.main:SetWidth(176)
    r.sec = W.Text(r, 11, C.text)
    r.sec:SetPoint("LEFT", COLS.sec, 0)
    r.sec:SetWidth(154)
    r.src = W.Text(r, 10, C.dim)
    r.src:SetPoint("LEFT", COLS.src, 0)
    return r
end

local function build(page)
    sp.refresh = W.Button(page, "Refresh roster", 120, function()
        local n = S.RefreshRoster()
        sp.status:SetText(n .. " guild members read.")
        ns.RefreshSpecs()
    end, true)
    sp.refresh:SetPoint("TOPLEFT", 0, 0)
    sp.ask = W.Button(page, "Ask guild for specs", 150, function() if S.AskGuild() then sp.status:SetText("Asked the guild. Answers arrive over the next few seconds.") end end)
    sp.ask:SetPoint("LEFT", sp.refresh, "RIGHT", 8, 0)
    sp.inspect = W.Button(page, "Inspect my group", 140, function()
        local n = S.InspectGroup()
        if n > 0 then sp.status:SetText("Inspecting " .. n .. " group members...") end
    end)
    sp.inspect:SetPoint("LEFT", sp.ask, "RIGHT", 8, 0)
    sp.copy = W.Button(page, "Copy list", 100, function()
        local text, n = S.Export(minLevel(), sp.onlineOnly)
        sp.box.edit:SetText(text)
        sp.box:Show()
        sp.back:Show()
        sp.list:Hide()
        sp.box.edit:SetFocus()
        sp.box.edit:HighlightText()
        sp.status:SetText(n .. " characters. Press Ctrl+C to copy, then paste into the sheet.")
    end)
    sp.copy:SetPoint("LEFT", sp.inspect, "RIGHT", 8, 0)

    local lbl = W.Text(page, 12, C.text)
    lbl:SetPoint("TOPLEFT", 0, -44)
    lbl:SetText("Minimum level")
    sp.level = W.Input(page, 56, true)
    sp.level:SetPoint("LEFT", lbl, "RIGHT", 12, 0)
    sp.level.edit:SetMaxLetters(2)
    sp.level.edit:SetText("1")
    sp.level.edit:SetScript("OnTextChanged", function() ns.RefreshSpecs() end)
    sp.online = W.Button(page, "Online only: off", 130, function()
        sp.onlineOnly = not sp.onlineOnly
        sp.online.text:SetText(sp.onlineOnly and "Online only: on" or "Online only: off")
        ns.RefreshSpecs()
    end)
    sp.online:SetPoint("LEFT", sp.level, "RIGHT", 14, 0)
    sp.status = W.Text(page, 11, C.dim)
    sp.status:SetPoint("LEFT", sp.online, "RIGHT", 14, 0)

    sp.share = W.Toggle(page, "Share my spec when guild leaders ask", "Sent as hidden addon traffic; only the addon of the leader who asked uses it.", 420,
        function() return S.ShareOn() end, function(v) if ns.db then ns.db.specShare = v and true or false end end)
    sp.share:SetPoint("TOPLEFT", 0, -78)

    for key, x in pairs(COLS) do
        local labels = { name = "CHARACTER", level = "LEVEL", rank = "RANK", main = "MAIN SPEC", sec = "SECONDARY SPEC", src = "SOURCE" }
        local h = W.Text(page, 10, C.dim)
        h:SetPoint("TOPLEFT", x + 4, -122)
        h:SetText(labels[key])
    end
    sp.list = W.ScrollArea(page, PAGE_W, BODY_H - 144)
    sp.list:SetPoint("TOPLEFT", 0, -138)
    sp.empty = W.Text(page, 12, C.dim)
    sp.empty:SetPoint("TOPLEFT", 4, -150)
    sp.empty:SetWidth(PAGE_W - 20)

    sp.box = W.ScrollEdit(page, PAGE_W, BODY_H - 144)
    sp.box:SetPoint("TOPLEFT", 0, -138)
    sp.box:Hide()
    sp.back = W.Button(page, "Back to list", 110, function()
        sp.box:Hide() sp.back:Hide() sp.list:Show() ns.RefreshSpecs()
    end)
    sp.back:SetPoint("TOPRIGHT", 0, -78)
    sp.back:Hide()
end

function ns.RefreshSpecs()
    if not sp.refresh then return end
    sp.share:Refresh()
    if #S.roster == 0 then S.ReadRoster() end
    local leader = S.IsLeader()
    local rows = leader and S.Rows(minLevel(), sp.onlineOnly) or {}
    local total, known = S.Counts(rows)
    for i = 1, #rows do
        local r = sp.rows[i]
        if not r then r = makeRow(i) sp.rows[i] = r end
        local e = rows[i]
        r:Show()
        r.name:SetText(classHex(e.m.class) .. e.m.name .. "|r" .. (e.m.online and "" or " |cff8c919c(off)|r"))
        r.level:SetText(tostring(e.m.level))
        r.rank:SetText(e.m.rank)
        local s = e.s
        r.main:SetText(s and s.main and S.SpecText(s.main, true) or "|cff8c919c-|r")
        r.sec:SetText(s and s.sec and S.SpecText(s.sec, true) or "|cff8c919c-|r")
        r.src:SetText(s and (s.src .. " " .. age(s.t)) or "")
    end
    for i = #rows + 1, #sp.rows do sp.rows[i]:Hide() end
    sp.list:SetContentHeight(math.max(#rows * ROW_H, 10))
    if not leader then
        sp.empty:SetText("This page is for guild leadership. (You can still answer requests; use the toggle above.)")
    elseif #S.roster == 0 then
        sp.empty:SetText("Press Refresh roster to read your guild.")
    elseif #rows == 0 then
        sp.empty:SetText("Nobody matches the filters.")
    else
        sp.empty:SetText("")
        if not sp.scanText then sp.scanText = true end
    end
    if leader and #rows > 0 and not (sp.status:GetText() or ""):find("Inspecting") then
        sp.status:SetText(string.format("%d members, %d with a known spec.", total, known))
    end
end

ns.RegisterPage({ key = "specs", label = "Guild specs", title = "Guild specs", sub = "Guild roster with level, rank, main and secondary spec. Leadership only.", order = 85,
    build = build, refresh = function() ns.RefreshSpecs() end })
