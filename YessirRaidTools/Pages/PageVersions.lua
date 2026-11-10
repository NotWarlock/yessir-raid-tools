-- PageVersions.lua: the "Versions" page. Leader or assistant presses Check group; the list shows who has
-- Yessir Raid Tools, which version, and who is out of date.
local addonName, ns = ...
local W = ns.W
local C = W.C
local PAGE_W, BODY_H = ns.PAGE_W, ns.BODY_H
local V = ns.Versions

local vp = { rows = {} }
ns.ui.versions = vp
local ROW_H, MAX_ROWS = 34, 100
vp.mode = "guild"

local STATE = {
    ok = "|cff40d973up to date|r", old = "|cffffbf33older|r", missing = "|cfff25252no reply|r",
    waiting = "|cff8c919cwaiting...|r", unknown = "|cff8c919cnot checked|r",
}

local function classHex(class)
    local cc = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    if not cc then return "|cffffffff" end
    return string.format("|cff%02x%02x%02x", math.floor(cc.r * 255 + 0.5), math.floor(cc.g * 255 + 0.5), math.floor(cc.b * 255 + 0.5))
end

local function build(page)
    vp.check = W.Button(page, "Check guild", 120, function()
        if vp.mode == "guild" then V.RequestGuild() else V.Request() end
    end, true)
    vp.check:SetPoint("TOPLEFT", 0, 0)
    vp.modeSeg = W.Segmented(page, 200, { { key = "guild", label = "Guild" }, { key = "group", label = "Raid / party" } },
        function() return vp.mode end, function(v) vp.mode = v ns.RefreshVersions() end)
    vp.modeSeg:SetPoint("TOPRIGHT", 0, 0)
    vp.print = W.Button(page, "Print to chat", 110, function()
        if vp.mode == "guild" then V.ReportGuild() else V.Report() end
    end)
    vp.print:SetPoint("LEFT", vp.check, "RIGHT", 8, 0)
    vp.status = W.Text(page, 11, C.dim)
    vp.status:SetPoint("LEFT", vp.print, "RIGHT", 14, 0)
    local al = W.Text(page, 12, C.text)
    al:SetPoint("TOPLEFT", 0, -44)
    al:SetText("Announce in")
    vp.dd = W.Dropdown(page, 150, function() return V.ChannelLabel(V.Channel()) end, function()
        local items = {}
        for _, c in ipairs(V.CHANNELS) do items[#items + 1] = { key = c.key, label = c.label } end
        return { items = items, onPick = function(it)
            if ns.db then ns.db.versionChannel = it.key end
            vp.dd:Refresh()
        end }
    end)
    vp.dd:SetPoint("TOPLEFT", 90, -40)
    vp.announce = W.Button(page, "Announce missing and old", 190, function() V.Announce() end)
    vp.announce:SetPoint("LEFT", vp.dd, "RIGHT", 8, 0)
    vp.notify = W.Button(page, "Whisper outdated players", 200, function()
        local targets = V.WhisperTargets()
        if #targets == 0 then V.WhisperOutdated() return end
        W.Confirm(string.format("Send a short whisper to %d player%s who answered with an older version?", math.min(#targets, 15), #targets == 1 and "" or "s"), function() V.WhisperOutdated() end)
    end)
    vp.notify:SetPoint("TOPLEFT", 0, -40)
    vp.help = W.Text(page, 10, C.dim)
    vp.help:SetPoint("TOPLEFT", 0, -72)
    vp.help:SetWidth(PAGE_W)
    vp.help:SetText("Guild: anyone can check every guildmate who is online. Raid / party: only the raid leader or an assistant. \"No reply\" means no addon, or a build too old to answer (guild checks need 1.4.6 or newer). Whispers only go to players who answered with an older version, once per 24 hours.")
    vp.list = W.ScrollArea(page, PAGE_W, BODY_H - 104)
    vp.list:SetPoint("TOPLEFT", 0, -100)
    for i = 1, MAX_ROWS do
        local row = W.Box(vp.list.content, C.card, C.border)
        row:SetSize(PAGE_W - 18, ROW_H - 4)
        row:SetPoint("TOPLEFT", 0, -(i - 1) * ROW_H)
        row.name = W.Text(row, 12, C.text)
        row.name:SetPoint("LEFT", 12, 0)
        row.ver = W.Text(row, 11, C.dim)
        row.ver:SetPoint("LEFT", 300, 0)
        row.state = W.Text(row, 11, C.dim)
        row.state:SetPoint("RIGHT", -12, 0)
        row.state:SetJustifyH("RIGHT")
        row:Hide()
        vp.rows[i] = row
    end
    vp.empty = W.Text(vp.list.content, 12, C.dim)
    vp.empty:SetPoint("TOPLEFT", 4, -6)
end

function ns.RefreshVersions()
    if not vp.check then return end
    vp.dd:Refresh()
    vp.modeSeg:Refresh()
    local guildMode = vp.mode == "guild"
    vp.check.text:SetText(guildMode and "Check guild" or "Check group")
    vp.dd:SetShown(not guildMode)
    vp.announce:SetShown(not guildMode)
    vp.notify:SetShown(guildMode)
    local list, counts, newest, checking, token
    if guildMode then
        list, counts, newest = V.GuildStatus()
        checking, token = V.guild.checking, V.guild.token
        for _, e in ipairs(list) do e.c = { display = e.name, class = e.class, name = string.lower(e.name) } end
    else
        list, counts, newest = V.Status()
        checking, token = V.checking, V.token
    end
    -- problems first
    local rank = { missing = 1, old = 2, waiting = 3, unknown = 4, ok = 5 }
    table.sort(list, function(a, b)
        if rank[a.state] ~= rank[b.state] then return rank[a.state] < rank[b.state] end
        return a.c.display < b.c.display
    end)
    for i = 1, MAX_ROWS do
        local row, e = vp.rows[i], list[i]
        if e then
            row:Show()
            row.name:SetText(classHex(e.c.class) .. e.c.display .. "|r")
            row.ver:SetText(e.version and ("v" .. e.version) or "")
            row.state:SetText(STATE[e.state] or "")
        else
            row:Hide()
        end
    end
    vp.list:SetContentHeight(math.max(#list * ROW_H, 10))
    vp.empty:SetText(#list == 0 and (guildMode and "Nobody is online in your guild." or "You are not in a group.") or "")
    local mineOld = newest and V.Compare(ns.version, newest) < 0
    if checking then
        vp.status:SetText("Checking...")
    elseif token then
        vp.status:SetText(string.format("%d up to date, |cffffbf33%d|r older, |cfff25252%d|r no reply. Newest seen: %s%s",
            counts.ok or 0, counts.old or 0, counts.missing or 0, tostring(newest or "?"),
            mineOld and ("  |cffffd24d(you have v" .. tostring(ns.version) .. ": update!)|r") or ""))
    elseif guildMode then
        vp.status:SetText((IsInGuild and IsInGuild()) and "Press Check guild." or "You are not in a guild.")
    else
        local ok, why = V.CanAsk()
        vp.status:SetText(ok and "Press Check group." or why)
    end
end

ns.RegisterPage({ key = "versions", label = "Versions", title = "Version check", sub = "See who in your guild or group has Yessir Raid Tools, which version, and who needs to update.", order = 120,
    build = build, refresh = function() ns.RefreshVersions() end })
