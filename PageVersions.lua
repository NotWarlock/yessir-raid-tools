-- PageVersions.lua: the "Versions" page. Leader or assistant presses Check group; the list shows who has
-- Yessir Raid Tools, which version, and who is out of date.
local addonName, ns = ...
local W = ns.W
local C = W.C
local PAGE_W, BODY_H = ns.PAGE_W, ns.BODY_H
local V = ns.Versions

local vp = { rows = {} }
ns.ui.versions = vp
local ROW_H, MAX_ROWS = 34, 40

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
    vp.check = W.Button(page, "Check group", 120, function() V.Request() end, true)
    vp.check:SetPoint("TOPLEFT", 0, 0)
    vp.print = W.Button(page, "Print to chat", 110, function() V.Report() end)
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
    vp.help = W.Text(page, 10, C.dim)
    vp.help:SetPoint("TOPLEFT", 0, -72)
    vp.help:SetWidth(PAGE_W)
    vp.help:SetText("Only the raid leader or an assistant can run the check. Everyone with version 0.4.0 or newer answers automatically. \"No reply\" means no addon, or a build older than 0.4.0 that cannot answer.")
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
    local list, counts, newest = V.Status()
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
    vp.empty:SetText(#list == 0 and "You are not in a group." or "")
    if V.checking then
        vp.status:SetText("Checking...")
    elseif V.token then
        vp.status:SetText(string.format("%d up to date, |cffffbf33%d|r older, |cfff25252%d|r no reply. Newest seen: %s",
            counts.ok or 0, counts.old or 0, counts.missing or 0, tostring(newest or "?")))
    else
        local ok, why = V.CanAsk()
        vp.status:SetText(ok and "Press Check group." or why)
    end
end

ns.RegisterPage({ key = "versions", label = "Versions", title = "Version check", sub = "See who in your group has Yessir Raid Tools and which version.", order = 120,
    build = build, refresh = function() ns.RefreshVersions() end })
