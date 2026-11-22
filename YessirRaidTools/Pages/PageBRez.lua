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

    local c2 = W.Card(page, "Names and call-out", half, 330)
    c2:SetPoint("TOPLEFT", half + 12, 0)
    local l = W.Text(c2, 12, C.text)
    l:SetPoint("TOPLEFT", 14, -42)
    l:SetText("Druid names")
    bp.names = W.Segmented(c2, inner, { { key = "hidden", label = "Hidden" }, { key = "bottom", label = "Below" }, { key = "right", label = "Right" },
        { key = "left", label = "Left" }, { key = "top", label = "Top" } },
        function() return B.NamesMode() end,
        function(k) if ns.db then ns.db.brezNames = k end B.ApplyNames() B.Repaint() end)
    bp.names:SetPoint("TOPLEFT", 14, -66)
    local nd = W.Text(c2, 10, C.dim)
    nd:SetPoint("TOPLEFT", 14, -98)
    nd:SetWidth(inner)
    nd:SetText("Where the names of the druids who can cast Rebirth are shown next to the icon, or hide them completely.")
    local cd = W.Text(c2, 10, C.dim)
    cd:SetPoint("TOPLEFT", 14, -142)
    cd:SetWidth(inner)
    cd:SetText("Click the icon to call the next druid for the battle res. A big flashing message appears on their screen. Order: Restoration, Balance, Feral in cat form, Feral in bear form. Only druids with Rebirth ready are picked.")
    bp.call = W.Toggle(c2, "Show the call on my screen", "When somebody in my group clicks the tracker and I am next, flash a message.", inner,
        function() return B.CallOn() end, function(v) if ns.db then ns.db.brezCall = v and true or false end end)
    bp.call:SetPoint("TOPLEFT", 14, -222)
end

function ns.RefreshBRez()
    if not bp.show then return end
    for _, k in ipairs({ "show", "raidOnly", "lock", "call" }) do bp[k]:Refresh() end
    bp.names:Refresh()
end

ns.RegisterPage({ key = "brez", label = "Battle res", title = "Battle res", sub = "The Rebirth tracker icon.", order = 67,
    build = build, refresh = function() ns.RefreshBRez() end })
