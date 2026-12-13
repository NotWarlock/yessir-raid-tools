-- PageGroups.lua: the "Groups" page. Saved raid group layouts.
local addonName, ns = ...
local W = ns.W
local C = W.C
local PAGE_W, BODY_H = ns.PAGE_W, ns.BODY_H
local G = ns.Groups

local gp = { rows = {}, view = "live" }
ns.ui.groups = gp
local sel
local ROWS = 10
local LIST_W = 230

local function hexOf(class)
    return (ns.ClassHex and class and ns.ClassHex(class)) or "ffffff"
end

local function build(page)
    local list = W.Card(page, "Saved layouts", LIST_W, BODY_H)
    list:SetPoint("TOPLEFT", 0, 0)
    for i = 1, ROWS do
        local b = CreateFrame("Button", nil, list)
        b:SetSize(LIST_W - 2, 32)
        b:SetPoint("TOPLEFT", 1, -32 - (i - 1) * 33)
        b.bg = W.Rect(b, "BACKGROUND", { 1, 1, 1, 0 })
        b.bg:SetAllPoints()
        b.bar = b:CreateTexture(nil, "ARTWORK")
        b.bar:SetPoint("TOPLEFT", 0, 0)
        b.bar:SetPoint("BOTTOMLEFT", 0, 0)
        b.bar:SetWidth(3)
        b.title = W.Text(b, 12, C.text)
        b.title:SetPoint("TOPLEFT", 12, -5)
        b.title:SetWidth(LIST_W - 28)
        b.sub = W.Text(b, 10, C.dim)
        b.sub:SetPoint("TOPLEFT", 12, -19)
        b.sub:SetWidth(LIST_W - 28)
        b:SetScript("OnClick", function() sel = i gp.view = "saved" ns.RefreshGroups() end)
        gp.rows[i] = b
    end
    gp.empty = W.Text(list, 11, C.dim)
    gp.empty:SetPoint("TOPLEFT", 14, -40)
    gp.empty:SetWidth(LIST_W - 28)
    gp.empty:SetText("Nothing saved yet. Set your raid groups up the way you like, name the layout on the right and save it.")

    local EW = PAGE_W - LIST_W - 12
    local inner = EW - 28
    local card = W.Card(page, "Layout", EW, BODY_H)
    card:SetPoint("TOPLEFT", LIST_W + 12, 0)

    local nl = W.Text(card, 12, C.text)
    nl:SetPoint("TOPLEFT", 14, -36)
    nl:SetText("Save the current groups as")
    gp.name = W.Input(card, 220, false)
    gp.name:SetPoint("TOPLEFT", 14, -56)
    gp.save = W.Button(card, "Save current groups", 170, function()
        local layout, why = G.SaveCurrent(gp.name.edit:GetText())
        if not layout then ns.Print(why or "Could not save.") return end
        for i, s in ipairs(G.List()) do if s == layout then sel = i end end
        ns.Print("Saved the layout \"" .. layout.name .. "\".")
        ns.RefreshGroups()
    end, true)
    gp.save:SetPoint("LEFT", gp.name, "RIGHT", 8, 0)

    gp.bLive = W.Button(card, "Live raid", 110, function() gp.view = "live" gp.pick = nil ns.RefreshGroups() end)
    gp.bLive:SetPoint("TOPLEFT", 14, -92)
    gp.bSaved = W.Button(card, "Saved layout", 110, function() gp.view = "saved" gp.pick = nil ns.RefreshGroups() end)
    gp.bSaved:SetPoint("LEFT", gp.bLive, "RIGHT", 6, 0)
    gp.title = W.Text(card, 13, C.text)
    gp.title:SetPoint("LEFT", gp.bSaved, "RIGHT", 14, 0)
    gp.status = W.Text(card, 11, C.dim)
    gp.status:SetPoint("TOPLEFT", 14, -124)
    gp.status:SetWidth(inner)

    gp.cols = {}
    gp.cells = {}
    local CW = math.floor((inner - 3 * 8) / 4)
    for g = 1, 8 do
        local col, row = (g - 1) % 4, math.floor((g - 1) / 4)
        local box = W.Box(card, C.input, C.border)
        box:SetSize(CW, 150)
        box:SetPoint("TOPLEFT", 14 + col * (CW + 8), -152 - row * 160)
        local h = W.Text(box, 10, C.dim)
        h:SetPoint("TOPLEFT", 8, -6)
        h:SetText("GROUP " .. g)
        local t = W.Text(box, 11, C.text)
        t:SetPoint("TOPLEFT", 8, -22)
        t:SetWidth(CW - 16)
        t:SetJustifyV("TOP")
        gp.cols[g] = t
        -- live view: five slots per group; click a player, then another player (swap) or a group slot (move)
        box.hit = CreateFrame("Button", nil, box)
        box.hit:SetAllPoints()
        box.hit:SetScript("OnClick", function() ns.GroupsClick(g, nil) end)
        gp.cells[g] = {}
        for k = 1, 5 do
            local c = CreateFrame("Button", nil, box)
            c:SetSize(CW - 8, 19)
            c:SetPoint("TOPLEFT", 4, -20 - (k - 1) * 20)
            c.bg = W.Rect(c, "BACKGROUND", { 1, 1, 1, 0 })
            c.bg:SetAllPoints()
            c.text = W.Text(c, 11, C.text)
            c.text:SetPoint("LEFT", 4, 0)
            c.text:SetWidth(CW - 16)
            c.text:SetJustifyH("LEFT")
            c:EnableMouse(true)
            c:SetFrameLevel(box:GetFrameLevel() + 3)
            c:RegisterForClicks("LeftButtonUp")
            c:SetScript("OnClick", function(self) ns.GroupsClick(g, self.member) end)
            c:RegisterForDrag("LeftButton")
            c:SetScript("OnDragStart", function(self)
                if not self.member then return end
                gp.pick = nil
                ns.GroupsClickSlot(g, self.member)   -- picks this player up
                gp.dragging = true
                if not gp.ghost then
                    gp.ghost = CreateFrame("Frame", nil, UIParent)
                    gp.ghost:SetFrameStrata("TOOLTIP")
                    gp.ghost:SetSize(150, 20)
                    gp.ghost.bg = W.Rect(gp.ghost, "BACKGROUND", { 0, 0, 0, 0.8 })
                    gp.ghost.bg:SetAllPoints()
                    gp.ghost.t = W.Text(gp.ghost, 12, C.text)
                    gp.ghost.t:SetPoint("LEFT", 6, 0)
                    gp.ghost:SetScript("OnUpdate", function(f)
                        local x, y = GetCursorPosition()
                        local sc = UIParent:GetEffectiveScale()
                        f:ClearAllPoints()
                        f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x / sc + 10, y / sc - 4)
                    end)
                end
                gp.ghost.t:SetText(self.member.display or "")
                gp.ghost:Show()
            end)
            c:SetScript("OnDragStop", function(self)
                if gp.ghost then gp.ghost:Hide() end
                if not gp.dragging then return end
                gp.dragging = false
                for tg = 1, 8 do
                    for k2 = 1, 5 do
                        local t = gp.cells[tg][k2]
                        if t ~= self and t:IsShown() and MouseIsOver(t) then
                            if gp.pick then ns.GroupsClickSlot(tg, t.member) end
                            return
                        end
                    end
                    if MouseIsOver(gp.cols[tg]:GetParent()) then
                        if gp.pick then ns.GroupsClickSlot(tg, nil) end
                        return
                    end
                end
                gp.pick = nil
                ns.RefreshGroups()
            end)
            gp.cells[g][k] = c
        end
    end

    gp.apply = W.Button(card, "Apply to raid", 140, function()
        if sel then G.Apply(sel) end
    end, true)
    gp.apply:SetPoint("BOTTOMLEFT", 14, 14)
    gp.del = W.Button(card, "Delete", 100, function()
        local s = sel and G.List()[sel]
        if not s then return end
        W.Confirm("Delete the layout \"" .. s.name .. "\"?", function()
            G.Delete(sel)
            sel = nil
            ns.RefreshGroups()
        end)
    end)
    gp.del:SetPoint("LEFT", gp.apply, "RIGHT", 8, 0)
    gp.note = W.Text(card, 10, C.dim)
    gp.note:SetPoint("BOTTOMLEFT", 14, 52)
    gp.note:SetText("Needs raid leader or assistant. Players who are not in the raid are skipped.")
    gp.auto = W.Toggle(card, "Keep the raid arranged like this layout", "Moves players into these groups as they join and when you edit the layout. Raid leader or assistant only.", inner,
        function() local s = sel and G.List()[sel] return G.IsAuto(s) end,
        function(v) local s = sel and G.List()[sel] if s then G.SetAuto(s, v) end ns.RefreshGroups() end)
    gp.auto:SetPoint("TOPLEFT", 14, -474)
    gp.hint = W.Text(card, 11, C.dim)
    gp.hint:SetPoint("BOTTOMLEFT", 14, 70)
    gp.hint:SetWidth(inner)
    local ev = CreateFrame("Frame")
    ev:RegisterEvent("GROUP_ROSTER_UPDATE")
    ev:SetScript("OnEvent", function() if gp.name and gp.name:IsVisible() then ns.RefreshGroups() end end)
end

-- Click entry point: shows what was clicked and any Lua error instead of failing silently.
function ns.GroupsClick(g, member)
    ns.Print("[groups] click: view=" .. tostring(gp.view) .. ", group " .. tostring(g) .. ", player " .. tostring(member and member.display or "none"))
    local ok, err = pcall(ns.GroupsClickSlot, g, member)
    if not ok then ns.Print("Groups click error: " .. tostring(err)) end
end

-- Move people in the live raid: pick a player, then click another player (they swap) or a group (a free slot).
function ns.GroupsClickSlot(g, member)
    if gp.view == "saved" then return ns.GroupsEditSlot(g, member) end
    if gp.view ~= "live" then return end
    if not IsInRaid() then ns.Print("You are not in a raid group.") return end
    if InCombatLockdown and InCombatLockdown() then ns.Print("You are in combat. Try again after the fight.") return end
    if not ns.CanManage() then ns.Print("You need to be raid leader or assistant to move players between groups.") return end
    if ns.StopApply then ns.StopApply() end
    local pick
    if gp.pick then
        for _, c in ipairs(ns.ReadGroup()) do if c.name == gp.pick then pick = c end end
    end
    if not pick then
        -- nothing picked yet: pick this player up
        gp.pick = member and member.name or nil
        if member then ns.Print("Picked up " .. (member.display or member.name) .. ". Click another player to swap, or a group to move there.") end
        ns.RefreshGroups()
        return
    end
    if member and member.name == pick.name then gp.pick = nil ns.RefreshGroups() return end
    local expectName, expectGroup
    if member then
        if member.subgroup == pick.subgroup then
            gp.pick = nil
            local list = {}
            for _, c in ipairs(ns.ReadGroup()) do if c.subgroup == pick.subgroup then list[#list + 1] = c end end
            table.sort(list, function(x, y) return x.index < y.index end)
            local ia, ib
            for i, c in ipairs(list) do if c.name == pick.name then ia = i elseif c.name == member.name then ib = i end end
            if ia and ib then
                list[ia], list[ib] = list[ib], list[ia]
                local wanted = {}
                for _, c in ipairs(list) do wanted[#wanted + 1] = c.name end
                ns.Print("Re-ordering group " .. pick.subgroup .. ": " .. pick.display .. " and " .. member.display .. " trade places (everyone steps out and back in).")
                ns.ReorderGroup(pick.subgroup, wanted)
            end
            ns.RefreshGroups()
            return
        end
        if not ns.RaidMove("swap", pick.index, member.index) then gp.pick = nil return end
        expectName, expectGroup = pick.name, member.subgroup
    elseif pick.subgroup ~= g then
        local n = 0
        for _, c in ipairs(ns.ReadGroup()) do if c.subgroup == g then n = n + 1 end end
        if n >= 5 then ns.Print("Group " .. g .. " is full. Click a player in it to swap instead.") return end
        if not ns.RaidMove("set", pick.index, g) then gp.pick = nil return end
        expectName, expectGroup = pick.name, g
    end
    if expectName and C_Timer and C_Timer.After then
        C_Timer.After(4, function()
            for _, c in ipairs(ns.ReadGroup()) do
                if c.name == expectName and c.subgroup ~= expectGroup then
                    local w = ns.WhoMovesBack()
                    ns.Print(c.display .. " was moved back to group " .. c.subgroup .. " by something else. " .. (#w > 0 and table.concat(w, "; ") or "YRT is not doing it, so it is another addon (MRT Raid Groups?)."))
                end
            end
        end)
    end
    -- check that the game really did it
    if expectName and C_Timer and C_Timer.After then
        C_Timer.After(0.8, function()
            for _, c in ipairs(ns.ReadGroup()) do
                if c.name == expectName and c.subgroup ~= expectGroup then
                    ns.Print("The game did not move " .. c.display .. " (still in group " .. c.subgroup .. "). Run /yrt groups debug and send me what it prints.")
                end
            end
        end)
    end
    gp.pick = nil
    if C_Timer and C_Timer.After then C_Timer.After(0.4, function() ns.RefreshGroups() end) end
    ns.RefreshGroups()
end

-- Saved layout: pick a player, then another player (swap groups) or a group (move there). The layout is saved at once;
-- with "keep the raid arranged" on, the raid follows right away.
function ns.GroupsEditSlot(g, member)
    local layout = sel and G.List()[sel]
    if not layout then return end
    if not gp.pick then
        gp.pick = member and member.name or nil
        ns.RefreshGroups()
        return
    end
    if member and member.name == gp.pick then gp.pick = nil ns.RefreshGroups() return end
    local pm = layout.members and layout.members[gp.pick]
    local pname = (pm and pm.d) or gp.pick
    if member then
        G.SwapMembers(layout, gp.pick, member.name)
        ns.Print("Layout \"" .. layout.name .. "\": " .. pname .. " and " .. (member.display or member.name) .. " swapped.")
    else
        local ok, why = G.MoveMember(layout, gp.pick, g)
        if not ok then ns.Print(why or "Could not move them.") return end
        ns.Print("Layout \"" .. layout.name .. "\": " .. pname .. " moved to group " .. g .. ".")
    end
    gp.pick = nil
    if G.IsAuto(layout) then G.AutoTick(true)
    else ns.Print("Only the saved layout changed. Press \"Apply to raid\" to move the real raid, or turn on \"Keep the raid arranged like this layout\".") end
    ns.RefreshGroups()
end

function ns.RefreshGroups()
    if not gp.name then return end
    local l = G.List()
    if sel and not l[sel] then sel = nil end
    if not sel and l[1] then sel = 1 end
    local r, g, b = W.Accent()
    local live = gp.view == "live"
    gp.bLive:SetActive(live)
    gp.bSaved:SetActive(not live)
    gp.empty:SetShown(#l == 0)
    for i = 1, ROWS do
        local row, s = gp.rows[i], l[i]
        if s then
            row:Show()
            local n = 0 for _ in pairs(s.members or {}) do n = n + 1 end
            row.title:SetText(s.name)
            row.sub:SetText(n .. " players")
            if i == sel then
                row.bg:SetColorTexture(r, g, b, 0.12)
                row.bar:SetColorTexture(r, g, b, 1)
            else
                row.bg:SetColorTexture(1, 1, 1, 0)
                row.bar:SetColorTexture(0, 0, 0, 0)
            end
        else
            row:Hide()
        end
    end
    local s = sel and l[sel]
    for gi = 1, 8 do
        for k = 1, 5 do gp.cells[gi][k]:SetShown(true) end
        gp.cols[gi]:Hide()
    end
    gp.apply:SetShown(not live)
    gp.del:SetShown(not live)
    gp.hint:SetShown(live)
    gp.auto:SetShown(s ~= nil)
    if gp.auto:IsShown() then gp.auto:Refresh() end
    if live then
        gp.title:SetText("")
        local grp = ns.ReadGroup()
        if not IsInRaid() then
            gp.status:SetText("You are not in a raid group. Invite people and turn the group into a raid first.")
        elseif gp.pick then
            gp.status:SetText("Now click another player to swap with, or a group to move into.")
        else
            gp.status:SetText("Click a player to pick them up." .. ((ns.db and ns.db.groupAuto) and ("|cffffaa33 Auto-arrange is ON for \"" .. ns.db.groupAuto .. "\": moves made here are undone. Edit the layout or turn it off below.|r") or ""))
        end
        gp.hint:SetText("Moves happen in the game straight away: click or drag a player onto another group, or onto a player in another group (they swap); onto a player in the same group they trade places inside the group (needs free slots elsewhere). Raid leader or assistant only. Use Save current groups to keep the result as a layout.")
        local by = {}
        for gi = 1, 8 do by[gi] = {} end
        for _, c in ipairs(grp) do
            local sg = c.subgroup or 1
            if by[sg] then by[sg][#by[sg] + 1] = c end
        end
        for gi = 1, 8 do
            table.sort(by[gi], function(a, b2) return (a.index or 0) < (b2.index or 0) end)
            for k = 1, 5 do
                local cell, m = gp.cells[gi][k], by[gi][k]
                cell.member = m
                if m then
                    cell.text:SetText("|cff" .. hexOf(m.class) .. m.display .. "|r")
                    cell.bg:SetColorTexture(r, g, b, (gp.pick == m.name) and 0.35 or 0)
                else
                    cell.text:SetText("|cff555555-|r")
                    cell.bg:SetColorTexture(1, 1, 1, 0)
                end
            end
        end
    else
        gp.title:SetText(s and s.name or "")
        if s then
            local st = G.Status(s)
            local txt = string.format("%d in the right group, %d to move, %d not in the raid", st.ok, st.move, st.missing)
            if #st.missingNames > 0 then txt = txt .. ": " .. table.concat(st.missingNames, ", ") end
            if gp.pick then txt = "Now click another player to swap with, or a group to move into." else txt = txt .. ". Click a player to move them in the layout." end
            gp.status:SetText(txt)
            local here = {}
            for _, c in ipairs(ns.ReadGroup()) do here[c.name] = true end
            for gi = 1, 8 do
                local members = G.GroupMembers(s, gi)
                for k = 1, 5 do
                    local cell, m = gp.cells[gi][k], members[k]
                    cell.member = m
                    if m then
                        local hex = here[m.name] and hexOf(m.class) or "777777"
                        cell.text:SetText("|cff" .. hex .. m.display .. "|r")
                        cell.bg:SetColorTexture(r, g, b, (gp.pick == m.name) and 0.35 or 0)
                    else
                        cell.text:SetText("|cff555555-|r")
                        cell.bg:SetColorTexture(1, 1, 1, 0)
                    end
                end
            end
        else
            gp.status:SetText("Nothing saved yet. Use the Live raid view and Save current groups.")
            for gi = 1, 8 do
                for k = 1, 5 do
                    local cell = gp.cells[gi][k]
                    cell.member = nil
                    cell.text:SetText("|cff555555-|r")
                    cell.bg:SetColorTexture(1, 1, 1, 0)
                end
            end
        end
    end
end

ns.RegisterPage({ key = "groups", label = "Groups", title = "Raid groups", sub = "Save the raid group layout and put it back with one click.", order = 52,
    build = build, refresh = function() ns.RefreshGroups() end })
