-- PageAddons.lua: the "Addons" page. Top: addons built into Yessir Raid Tools (sideloaded) with on/off switches.
local addonName, ns = ...
local W = ns.W
local C = W.C
local PAGE_W, BODY_H = ns.PAGE_W, ns.BODY_H
local S = ns.Sideload

local ad = { builtin = {} }
ns.ui.addons = ad
local BUILTIN_ROW_H = 78   -- label, up to 3 lines of description, then the credit line
local MAX_BUILTIN = 3

local function build(page)
    local inner = PAGE_W - 28

    -- built-in addons
    local top = W.Card(page, "Built-in addons", PAGE_W, 40 + MAX_BUILTIN * BUILTIN_ROW_H)
    top:SetPoint("TOPLEFT", 0, 0)
    ad.top = top
    for i = 1, MAX_BUILTIN do
        local y = -34 - (i - 1) * BUILTIN_ROW_H
        local row = W.Toggle(top, "", "", inner - 180,
            function() local d = S.list[i] return d and S.IsOn(d.key) or false end,
            function(v)
                local d = S.list[i]
                if not d then return end
                S.Set(d.key, v)
                ns.Print(d.name .. (v and " |cff40d973on|r." or " |cfff25252off|r."))
            end)
        row:SetPoint("TOPLEFT", 14, y)
        row.test = W.Button(top, "Test", 70, function()
            local d = S.list[i]
            if d and d.test then d.test() end
        end)
        row.test:SetPoint("TOPRIGHT", -14, y - 6)
        row.opts = W.Button(top, "Options", 80, function()
            local d = S.list[i]
            if d and d.options then d.options() end
        end)
        row.opts:SetPoint("RIGHT", row.test, "LEFT", -8, 0)
        row.credit = W.Text(top, 9, C.dim)
        row.credit:SetPoint("TOPLEFT", row.desc, "BOTTOMLEFT", 0, -3)   -- under the description, however many lines it wraps to
        row.credit:SetWidth(inner - 180 - 60)
        ad.builtin[i] = row
    end
end

function ns.RefreshAddons()
    if not ad.top then return end
    for i = 1, MAX_BUILTIN do
        local row, d = ad.builtin[i], S.list[i]
        if d then
            row:Show()
            row.test:SetShown(d.test ~= nil)
            row.opts:SetShown(d.options ~= nil)
            row.label:SetText(d.name)
            row.desc:SetText(d.notes or "")
            row.credit:SetText(d.credit or "")
            row:Refresh()
        else
            row:Hide()
            row.test:Hide()
            row.opts:Hide()
            row.credit:SetText("")
        end
    end
end

ns.RegisterPage({ key = "addons", label = "Addons", title = "Addons", sub = "Switch the addons built into Yessir Raid Tools on and off.", order = 80,
    build = build, refresh = function() ns.RefreshAddons() end })
