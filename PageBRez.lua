-- PageBRez.lua: the "Battle res" page. Settings for the Rebirth tracker icon.
local addonName, ns = ...
local W = ns.W
local C = W.C
local PAGE_W, BODY_H = ns.PAGE_W, ns.BODY_H
local B = ns.BRez

local bp = {}
ns.ui.brez = bp

local function build(page)
    local half = math.floor((PAGE_W - 12) / 2)
    local inner = half - 28

    local c1 = W.Card(page, "Battle res tracker", half, 330)
    c1:SetPoint("TOPLEFT", 0, 0)
    local d = W.Text(c1, 10, C.dim)
    d:SetPoint("TOPLEFT", 14, -40)
    d:SetWidth(inner)
    d:SetText("A Rebirth icon that lists, by name, every druid in your group who can cast it right now. The icon is greyed out when no druid is ready, or when there are none. Rebirth is not shared in this version, so cooldowns are taken from spell casts and reset after every boss.")
    bp.show = W.Toggle(c1, "Show the tracker", "Drag it anywhere; drag its corner to resize.", inner,
        function() return B.ShowOn() end, function(v) if ns.db then ns.db.brezShow = v and true or false end B.Repaint() end)
    bp.show:SetPoint("TOPLEFT", 14, -108)
    bp.raidOnly = W.Toggle(c1, "Only in a raid group", "Hide it in parties and when solo. Off by default.", inner,
        function() return B.RaidOnly() end,
        function(v) if ns.db then ns.db.brezRaidOnly = v and true or false end B.Repaint() end)
    bp.raidOnly:SetPoint("TOPLEFT", 14, -152)
    bp.lock = W.Toggle(c1, "Lock position", "Stops the tracker from being dragged. Untick to move it.", inner,
        function() return B.Locked() end,
        function(v) if ns.db then ns.db.brezLock = v and true or false end B.Repaint() end)
    bp.lock:SetPoint("TOPLEFT", 14, -196)
    bp.reset = W.Button(c1, "Reset position and size", 190, function() B.ResetPosition() end)
    bp.reset:SetPoint("TOPLEFT", 14, -250)
end

function ns.RefreshBRez()
    if not bp.show then return end
    for _, k in ipairs({ "show", "raidOnly", "lock" }) do bp[k]:Refresh() end
end

ns.RegisterPage({ key = "brez", label = "Battle res", title = "Battle res", sub = "The Rebirth tracker icon.", order = 67,
    build = build, refresh = function() ns.RefreshBRez() end })
