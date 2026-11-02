-- PageBuffs.lua: the "Buffs" page. Which raid buffs the ready check popup looks for, plus your own spell ids.
local addonName, ns = ...
local W = ns.W
local C = W.C
local PAGE_W, BODY_H = ns.PAGE_W, ns.BODY_H
local B = ns.Buffs

local bp = { cats = {}, custom = {} }
ns.ui.buffs = bp
local MAX_CUSTOM = 8

local function build(page)
    -- the page is taller than the window, so it scrolls
    bp.area = W.ScrollArea(page, PAGE_W, BODY_H)
    bp.area:SetPoint("TOPLEFT", 0, 0)
    local root = bp.area.content
    local CW = PAGE_W - 12
    local inner = CW - 28
    local top = W.Card(root, "Ready check buff popup", CW, 150)
    top:SetPoint("TOPLEFT", 0, 0)
    bp.on = W.Toggle(top, "Check my buffs on a ready check", "A small popup lists the buffs you are missing when a ready check starts.", inner,
        function() return B.Enabled() end,
        function(v) if ns.db then ns.db.buffsOn = v and true or false end end)
    bp.on:SetPoint("TOPLEFT", 14, -34)
    bp.always = W.Toggle(top, "Show the popup even when nothing is missing", "Off = it only appears when a buff is missing.", inner,
        function() return ns.db and ns.db.buffsAlways end,
        function(v) if ns.db then ns.db.buffsAlways = v and true or false end end)
    bp.always:SetPoint("TOPLEFT", 14, -76)
    bp.test = W.Button(top, "Test popup", 110, function() B.Show(true) end)
    bp.test:SetPoint("TOPLEFT", 14, -114)
    bp.report = W.Button(top, "Print my buffs", 120, function() B.Report() end)
    bp.report:SetPoint("LEFT", bp.test, "RIGHT", 8, 0)

    local colW = math.floor((CW - 28) / 2)
    local cats = W.Card(root, "Raid buffs to check", CW, 40 + math.ceil(#B.CATEGORIES / 2) * 40)
    cats:SetPoint("TOPLEFT", 0, -162)
    for i, c in ipairs(B.CATEGORIES) do
        local col, row = (i - 1) % 2, math.floor((i - 1) / 2)
        local t = W.Toggle(cats, c.label, "", colW - 20,
            function() return B.CategoryOn(c.key) end,
            function(v) B.SetCategory(c.key, v) end)
        t.desc:Hide()
        t:SetHeight(26)
        t:SetPoint("TOPLEFT", 14 + col * colW, -34 - row * 40)
        bp.cats[c.key] = t
    end
    local catsH = 40 + math.ceil(#B.CATEGORIES / 2) * 40

    local cardCH = 112 + MAX_CUSTOM * 24
    bp.cardC = W.Card(root, "Your own buffs (spell id)", CW, cardCH)
    bp.cardC:SetPoint("TOPLEFT", 0, -(162 + catsH + 12))
    bp.area:SetContentHeight(162 + catsH + 12 + cardCH + 10)
    local help = W.Text(bp.cardC, 10, C.dim)
    help:SetPoint("TOPLEFT", 14, -32)
    help:SetWidth(inner)
    help:SetText("Add the spell id of any buff you also want checked (the number in a wowhead spell link). Another rank of the same spell counts too.")
    bp.id = W.Input(bp.cardC, 120, true)
    bp.id:SetPoint("TOPLEFT", 14, -62)
    bp.add = W.Button(bp.cardC, "Add buff", 100, function()
        local ok, res = B.AddCustom(bp.id.edit:GetText())
        if ok then bp.id.edit:SetText("") ns.Print("Now checking: " .. res) else ns.Print(res) end
        ns.RefreshBuffs()
    end, true)
    bp.add:SetPoint("LEFT", bp.id, "RIGHT", 8, 0)
    for i = 1, MAX_CUSTOM do
        local line = {}
        line.text = W.Text(bp.cardC, 12, C.text)
        line.text:SetPoint("TOPLEFT", 14, -100 - (i - 1) * 24)
        line.rm = CreateFrame("Button", nil, bp.cardC)
        line.rm:SetSize(24, 20)
        line.rm:SetPoint("TOPRIGHT", -14, -98 - (i - 1) * 24)
        line.rm.text = W.Text(line.rm, 12, C.dim)
        line.rm.text:SetPoint("CENTER", 0, 0)
        line.rm.text:SetText("X")
        line.rm:SetScript("OnClick", function() if line.id then B.RemoveCustom(line.id) ns.RefreshBuffs() end end)
        bp.custom[i] = line
    end
    bp.none = W.Text(bp.cardC, 11, C.dim)
    bp.none:SetPoint("TOPLEFT", 14, -100)
    bp.none:SetText("No extra buffs yet.")
end

function ns.RefreshBuffs()
    if not bp.on then return end
    bp.on:Refresh() bp.always:Refresh()
    for _, t in pairs(bp.cats) do t:Refresh() end
    local list = B.CustomList()
    for i = 1, MAX_CUSTOM do
        local e, line = list[i], bp.custom[i]
        if e then
            line.id = e.id
            line.text:SetText(tostring(e.name) .. "   |cff8c919c(" .. tostring(e.id) .. ")|r")
            line.rm:Show()
        else
            line.id = nil
            line.text:SetText("")
            line.rm:Hide()
        end
    end
    bp.none:SetShown(#list == 0)
end

ns.RegisterPage({ key = "buffs", label = "Buffs", title = "Buff check", sub = "Ready check reminder for your raid buffs and your own spell ids.", order = 70,
    build = build, refresh = function() ns.RefreshBuffs() end })
