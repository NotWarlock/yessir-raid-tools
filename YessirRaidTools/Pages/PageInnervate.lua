-- PageInnervate.lua: the "Innervate" page. Settings for the Innervate tracker icon (shown to healers).
local addonName, ns = ...
local W = ns.W
local C = W.C
local PAGE_W = ns.PAGE_W
local B = ns.Innervate

local ip = {}
ns.ui.innervate = ip

local function build(page)
    local half = math.floor((PAGE_W - 12) / 2)
    local inner = half - 28

    local c1 = W.Card(page, "Innervate tracker", half, 330)
    c1:SetPoint("TOPLEFT", 0, 0)
    local d = W.Text(c1, 10, C.dim)
    d:SetPoint("TOPLEFT", 14, -40)
    d:SetWidth(inner)
    d:SetText("An Innervate icon that lists, by name, every druid in your group who can cast it right now. It only shows while your role is healer. Druids with YRT report their own cooldown, also during combat, so you see it even when the cast was out of sight.")
    ip.show = W.Toggle(c1, "Show the tracker (healers)", "Drag it anywhere; drag its corner to resize.", inner,
        function() return B.ShowOn() end, function(v) if ns.db then ns.db.innShow = v and true or false end B.Repaint() end)
    ip.show:SetPoint("TOPLEFT", 14, -108)
    ip.raidOnly = W.Toggle(c1, "Only in a raid group", "Hide it in parties and when solo. Off by default.", inner,
        function() return B.RaidOnly() end,
        function(v) if ns.db then ns.db.innRaidOnly = v and true or false end B.Repaint() end)
    ip.raidOnly:SetPoint("TOPLEFT", 14, -152)
    ip.lock = W.Toggle(c1, "Lock position", "Stops the tracker from being dragged. Untick to move it.", inner,
        function() return B.Locked() end,
        function(v) if ns.db then ns.db.innLock = v and true or false end B.Repaint() end)
    ip.lock:SetPoint("TOPLEFT", 14, -196)
    ip.reset = W.Button(c1, "Reset position and size", 190, function() B.ResetPosition() end)
    ip.reset:SetPoint("TOPLEFT", 14, -250)

    local c2 = W.Card(page, "Names", half, 330)
    c2:SetPoint("TOPLEFT", half + 12, 0)
    local l = W.Text(c2, 12, C.text)
    l:SetPoint("TOPLEFT", 14, -42)
    l:SetText("Druid names")
    ip.names = W.Segmented(c2, inner, { { key = "hidden", label = "Hidden" }, { key = "bottom", label = "Below" }, { key = "right", label = "Right" },
        { key = "left", label = "Left" }, { key = "top", label = "Top" } },
        function() return B.NamesMode() end,
        function(k) if ns.db then ns.db.innNames = k end B.ApplyNames() B.Repaint() end)
    ip.names:SetPoint("TOPLEFT", 14, -66)
    local nd = W.Text(c2, 10, C.dim)
    nd:SetPoint("TOPLEFT", 14, -98)
    nd:SetWidth(inner)
    nd:SetText("Where the names of the druids who can cast Innervate are shown next to the icon, or hide them completely. The icon is grey when none of them is ready. Hover it for every druid and their timer.")
end

function ns.RefreshInnervate()
    if not ip.show then return end
    for _, k in ipairs({ "show", "raidOnly", "lock" }) do ip[k]:Refresh() end
    ip.names:Refresh()
end

ns.RegisterPage({ key = "innervate", label = "Innervate", title = "Innervate", sub = "The Innervate tracker icon for healers.", order = 68,
    build = build, refresh = function() ns.RefreshInnervate() end })
