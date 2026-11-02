-- PageProfiles.lua: the "Profiles" page. Save your settings under a name and pick which profile each
-- character uses; it is loaded when that character logs in.
local addonName, ns = ...
local W = ns.W
local C = W.C
local PAGE_W, BODY_H = ns.PAGE_W, ns.BODY_H
local P = ns.Profiles

local pp = {}
ns.ui.profiles = pp
local NONE = "None (shared account settings)"

local function build(page)
    local CW = PAGE_W
    local inner = CW - 28
    local card = W.Card(page, "Profile for this character", CW, 250)
    card:SetPoint("TOPLEFT", 0, 0)
    pp.char = W.Text(card, 12, C.text)
    pp.char:SetPoint("TOPLEFT", 14, -34)

    local l1 = W.Text(card, 12, C.text)
    l1:SetPoint("TOPLEFT", 14, -66)
    l1:SetText("Profile in use")
    pp.dd = W.Dropdown(card, 300, function() return P.Active() or NONE end, function()
        local items = { { key = "", label = NONE } }
        for _, name in ipairs(P.List()) do items[#items + 1] = { key = name, label = name } end
        return { items = items, onPick = function(it)
            if it.key == "" then
                P.Use(nil)
                ns.Print("This character now uses the shared account settings.")
            else
                P.Use(it.key)
                ns.Print("Loaded profile " .. it.key .. " for " .. P.CharName() .. ".")
            end
            ns.RefreshProfiles()
        end }
    end)
    pp.dd:SetPoint("TOPLEFT", 160, -62)

    pp.save = W.Button(card, "Save settings to profile", 190, function()
        local ok, res = P.Save()
        if ok then ns.Print("Saved your settings to " .. res .. ".") else ns.Print(res or "Could not save.") end
        ns.RefreshProfiles()
    end)
    pp.save:SetPoint("TOPLEFT", 14, -100)
    pp.delete = W.Button(card, "Delete profile", 130, function()
        local name = P.Active()
        if name and P.Delete(name) then ns.Print("Deleted profile " .. name .. ".") end
        ns.RefreshProfiles()
    end)
    pp.delete:SetPoint("LEFT", pp.save, "RIGHT", 8, 0)

    local l2 = W.Text(card, 12, C.text)
    l2:SetPoint("TOPLEFT", 14, -148)
    l2:SetText("New profile from my current settings")
    pp.name = W.Input(card, 240)
    pp.name:SetPoint("TOPLEFT", 14, -172)
    pp.create = W.Button(card, "Create and use", 140, function()
        local ok, res = P.Create(pp.name.edit:GetText())
        if ok then
            ns.Print("Created profile " .. res .. " and set it for " .. P.CharName() .. ".")
            pp.name.edit:SetText("")
        else
            ns.Print(res)
        end
        ns.RefreshProfiles()
    end, true)
    pp.create:SetPoint("LEFT", pp.name, "RIGHT", 8, 0)
    pp.help = W.Text(card, 10, C.dim)
    pp.help:SetPoint("TOPLEFT", 14, -206)
    pp.help:SetWidth(inner)
    pp.help:SetText("A profile keeps window, pinned note and map, invite, combat log, sharing and gear settings. It does not keep plans, notes or maps. "
        .. "It loads when this character logs in and is saved again when you log out or press Save.")

    pp.cardB = W.Card(page, "Characters with a profile", CW, 220)
    pp.cardB:SetPoint("TOPLEFT", 0, -262)
    pp.lines = {}
    for i = 1, 10 do
        local t = W.Text(pp.cardB, 12, C.text)
        t:SetPoint("TOPLEFT", 14, -34 - (i - 1) * 17)
        pp.lines[i] = t
    end
    pp.none = W.Text(pp.cardB, 11, C.dim)
    pp.none:SetPoint("TOPLEFT", 14, -34)
    pp.none:SetText("No character has a profile yet. Create one above, then log in on your other characters and pick it.")
end

function ns.RefreshProfiles()
    if not pp.dd then return end
    pp.char:SetText("Character: |cffffd100" .. P.CharKey() .. "|r")
    pp.dd:Refresh()
    local hasActive = P.Active() ~= nil
    pp.save:SetShown(hasActive)
    pp.delete:SetShown(hasActive)
    local list = P.Assignments()
    for i = 1, 10 do
        local a = list[i]
        pp.lines[i]:SetText(a and (a.char .. "   >   |cff40d973" .. a.profile .. "|r") or "")
    end
    pp.none:SetShown(#list == 0)
end

ns.RegisterPage({ key = "profiles", label = "Profiles", title = "Profiles", sub = "Save your settings and use a different set on each character.", order = 110,
    build = build, refresh = function() ns.RefreshProfiles() end })
