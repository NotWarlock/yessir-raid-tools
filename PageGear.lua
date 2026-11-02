-- PageGear.lua: the "Gear" page. Left: everybody in your group with the enchant slots that are missing.
-- Right: every gear slot of the selected player with the item and its enchant.
local addonName, ns = ...
local W = ns.W
local C = W.C
local PAGE_W, BODY_H = ns.PAGE_W, ns.BODY_H
local G = ns.Gear

local gp = { rows = {}, lines = {}, chips = {} }
ns.ui.gear = gp
local sel
local ROW_H, MAX_ROWS = 68, 40
local LIST_W = 292
local STATE_TEXT = {
    pending = "|cff8c919cwaiting|r", range = "|cffffbf33unavailable|r", offline = "|cff8c919coffline|r",
    timeout = "|cffffbf33no answer|r",
}

local function classHex(class)
    local cc = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    if not cc then return "|cffffffff" end
    return string.format("|cff%02x%02x%02x", math.floor(cc.r * 255 + 0.5), math.floor(cc.g * 255 + 0.5), math.floor(cc.b * 255 + 0.5))
end

-- Item name in its rarity colour (poor grey, common white, uncommon green, rare blue, epic purple, ...).
local function itemText(s)
    local name = string.match(s.link or "", "%[(.-)%]") or "?"
    local q = s.quality or G.QualityOf(s.link)
    s.quality = q
    local hex = G.QualityHex(q)
    if hex then return "|c" .. hex .. name .. "|r" end
    return name
end

-- everybody in the group, most missing first
local function entries()
    G.Prune()
    local out = {}
    for _, c in ipairs(ns.ReadGroup()) do
        local rec = G.data[c.name]
        local miss, checked = {}, 0
        if rec then miss, checked = G.Missing(rec) end
        out[#out + 1] = { c = c, rec = rec, miss = miss, checked = checked }
    end
    local onlyBad = ns.db and ns.db.gearOnlyMissing
    if onlyBad then
        local f = {}
        for _, e in ipairs(out) do if #e.miss > 0 then f[#f + 1] = e end end
        out = f
    end
    table.sort(out, function(a, b)
        if #a.miss ~= #b.miss then return #a.miss > #b.miss end
        return a.c.display < b.c.display
    end)
    return out
end

local function build(page)
    local cardW = PAGE_W - LIST_W - 12
    gp.scan = W.Button(page, "Scan group", 110, function() G.Scan(false) end, true)
    gp.scan:SetPoint("TOPLEFT", 0, 0)
    gp.again = W.Button(page, "Scan the rest", 110, function() G.Scan(true) end)
    gp.again:SetPoint("LEFT", gp.scan, "RIGHT", 8, 0)
    gp.only = W.Button(page, "Only missing", 110, function()
        if ns.db then ns.db.gearOnlyMissing = not ns.db.gearOnlyMissing end
        ns.RefreshGear()
    end)
    gp.only:SetPoint("LEFT", gp.again, "RIGHT", 8, 0)
    gp.status = W.Text(page, 11, C.dim)
    gp.status:SetPoint("LEFT", gp.only, "RIGHT", 14, 0)

    -- slots that count
    local cl = W.Text(page, 10, C.dim)
    cl:SetPoint("TOPLEFT", 0, -38)
    cl:SetText("Check enchants on:")
    local x = 0
    for _, slot in ipairs(G.SLOTS) do
        if slot.check then
            local b
            b = W.Button(page, slot.label, 20 + string.len(slot.label) * 6, function()
                G.SetChecking(slot.key, not G.Checking(slot.key))
                ns.RefreshGear()
            end)
            b:SetPoint("TOPLEFT", x, -54)
            b:SetHeight(22)
            x = x + 20 + string.len(slot.label) * 6 + 4
            gp.chips[slot.key] = b
        end
    end

    local function setAll(on)
        for _, slot in ipairs(G.SLOTS) do if slot.check then G.SetChecking(slot.key, on) end end
        ns.RefreshGear()
    end
    local allB = W.Button(page, "All", 40, function() setAll(true) end)
    allB:SetPoint("TOPLEFT", 100, -34)
    allB:SetHeight(18)
    local noneB = W.Button(page, "None", 46, function() setAll(false) end)
    noneB:SetPoint("LEFT", allB, "RIGHT", 4, 0)
    noneB:SetHeight(18)

    -- left list
    gp.list = W.ScrollArea(page, LIST_W, BODY_H - 90)
    gp.list:SetPoint("TOPLEFT", 0, -86)
    for i = 1, MAX_ROWS do
        local row = W.Box(gp.list.content, C.card, C.border)
        row:SetSize(LIST_W - 14, ROW_H - 4)
        row:SetPoint("TOPLEFT", 0, -(i - 1) * ROW_H)
        row:EnableMouse(true)
        row.name = W.Text(row, 12, C.text)
        row.name:SetPoint("TOPLEFT", 10, -7)
        row.sum = W.Text(row, 10, C.dim)
        row.sum:SetPoint("TOPRIGHT", -10, -8)
        row.sum:SetJustifyH("RIGHT")
        row.miss = W.Text(row, 10, C.dim)
        row.miss:SetPoint("TOPLEFT", 10, -24)
        row.miss:SetWidth(LIST_W - 36)
        row.miss:SetHeight(36)
        row.miss:SetJustifyH("LEFT")
        row.miss:SetJustifyV("TOP")
        row:SetScript("OnMouseUp", function()
            if row.entry then sel = row.entry.c.name ns.RefreshGear() end
        end)
        row:Hide()
        gp.rows[i] = row
    end
    gp.empty = W.Text(gp.list.content, 12, C.dim)
    gp.empty:SetPoint("TOPLEFT", 4, -6)
    gp.empty:SetWidth(LIST_W - 30)

    -- right: slot details
    gp.card = W.Card(page, "Gear", cardW, BODY_H - 90)
    gp.card:SetPoint("TOPLEFT", LIST_W + 12, -86)
    gp.title = W.Text(gp.card, 13, C.text)
    gp.title:SetPoint("TOPLEFT", 14, -34)
    for i, slot in ipairs(G.SLOTS) do
        local y = -54 - (i - 1) * 22
        local line = CreateFrame("Button", nil, gp.card)
        line:SetSize(cardW - 20, 20)
        line:SetPoint("TOPLEFT", 10, y)
        line.slot = W.Text(line, 11, C.dim)
        line.slot:SetPoint("LEFT", 4, 0)
        line.item = W.Text(line, 11, C.text)
        line.item:SetPoint("LEFT", 72, 0)
        line.item:SetWidth(150)
        line.item:SetJustifyH("LEFT")
        if line.item.SetWordWrap then line.item:SetWordWrap(false) end
        line.ench = W.Text(line, 11, C.dim)
        line.ench:SetPoint("RIGHT", -4, 0)
        line.ench:SetWidth(cardW - 20 - 72 - 154)
        line.ench:SetJustifyH("RIGHT")
        if line.ench.SetWordWrap then line.ench:SetWordWrap(false) end
        line.slot:SetText(slot.label)
        line:SetScript("OnEnter", function()
            if line.link and GameTooltip then
                pcall(function() GameTooltip:SetOwner(line, "ANCHOR_LEFT") GameTooltip:SetHyperlink(line.link) GameTooltip:Show() end)
            end
        end)
        line:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
        gp.lines[i] = line
    end
    gp.note = W.Text(gp.card, 10, C.dim)
    gp.note:SetPoint("BOTTOMLEFT", 14, 10)
    gp.note:SetWidth(cardW - 28)
    gp.note:SetText("Players are inspected from anywhere. Slots that cannot be enchanted show a dash.")
end

local function paintDetail(e)
    for i, slot in ipairs(G.SLOTS) do
        local line = gp.lines[i]
        local s = e and e.rec and e.rec.slots and e.rec.slots[slot.id]
        line.link = s and s.link or nil
        if not e or not e.rec or not e.rec.slots then
            line.item:SetText("")
            line.ench:SetText("")
        elseif not s then
            line.item:SetText("|cff5c6068empty|r")
            line.ench:SetText("")
        else
            line.item:SetText(itemText(s))
            if (s.enchant or 0) ~= 0 then
                line.ench:SetText("|cff40d973" .. tostring(s.enchantName or ("Enchant #" .. s.enchant)) .. "|r")
            elseif s.enchantable and G.Checking(slot.key) then
                line.ench:SetText("|cfff25252MISSING|r")
            elseif s.enchantable then
                line.ench:SetText("|cff8c919cnone|r")
            else
                line.ench:SetText("|cff5c6068-|r")
            end
        end
    end
end

function ns.RefreshGear()
    if not gp.scan then return end
    local list = entries()
    local scanned, bad = 0, 0
    for _, c in ipairs(ns.ReadGroup()) do
        local rec = G.data[c.name]
        if rec and rec.state == "ok" then
            scanned = scanned + 1
            if #(G.Missing(rec)) > 0 then bad = bad + 1 end
        end
    end
    local total = #ns.ReadGroup()
    gp.status:SetText(G.scanning and "Scanning..." or string.format("%d of %d scanned, |cfff25252%d|r with missing enchants", scanned, total, bad))
    gp.only:SetActive(ns.db and ns.db.gearOnlyMissing)
    for key, b in pairs(gp.chips) do b:SetActive(G.Checking(key)) end
    if not sel or not G.data[sel] then
        sel = list[1] and list[1].c.name or nil
    end
    local selEntry
    for i = 1, MAX_ROWS do
        local row, e = gp.rows[i], list[i]
        if e then
            row.entry = e
            row:Show()
            local rec = e.rec
            row.name:SetText(classHex(e.c.class) .. e.c.display .. "|r")
            if not rec then
                row.sum:SetText("|cff8c919cnot scanned|r")
                row.miss:SetText("")
            elseif rec.state == "ok" or (rec.slots and rec.scanned) then
                if #e.miss > 0 then
                    row.sum:SetText("|cfff25252" .. #e.miss .. " missing|r")
                    row.miss:SetText(table.concat(e.miss, ", "))
                elseif e.checked == 0 then
                    row.sum:SetText("|cff8c919cnothing to check|r")
                    row.miss:SetText("")
                else
                    row.sum:SetText("|cff40d973all enchanted|r")
                    row.miss:SetText("")
                end
                if rec.state ~= "ok" then row.miss:SetText((STATE_TEXT[rec.state] or "") .. "  (older scan)  " .. (row.miss:GetText() or "")) end
            else
                row.sum:SetText(STATE_TEXT[rec.state] or "")
                row.miss:SetText("")
            end
            local selected = (sel == e.c.name)
            if row.SetBackdropBorderColor then
                local r, g, b = W.Accent()
                if selected then row:SetBackdropBorderColor(r, g, b, 1) else row:SetBackdropBorderColor(C.border[1], C.border[2], C.border[3], 1) end
            end
            if selected then selEntry = e end
        else
            row.entry = nil
            row:Hide()
        end
    end
    gp.list:SetContentHeight(math.max(#list * ROW_H, 10))
    if #list == 0 then
        gp.empty:SetText(ns.db and ns.db.gearOnlyMissing and "Nobody has missing enchants (or nobody is scanned yet)." or "Nobody in your group. Join a party or raid, then press Scan group.")
    else
        gp.empty:SetText("")
    end
    if selEntry then
        gp.title:SetText(classHex(selEntry.c.class) .. selEntry.c.display .. "|r")
    else
        gp.title:SetText("")
    end
    paintDetail(selEntry)
end

ns.RegisterPage({ key = "gear", label = "Gear", title = "Gear check", sub = "Inspect your group and see which slots are missing enchants.", order = 60,
    build = build, refresh = function() ns.RefreshGear() end })
