-- Gear.lua: inspects the people in your group and records what is on each gear slot, with the enchant on it.
-- A slot that can be enchanted and has none is reported as missing. Uses NotifyInspect / INSPECT_READY (no range
-- limit on Forever). Your own gear is read without inspecting.
local addonName, ns = ...

local G = {}
ns.Gear = G
G.data = {}          -- [lowercase name] = record

local function safe(v)
    if type(issecretvalue) == "function" and issecretvalue(v) then return nil end
    return v
end

-- Every slot that is shown. id = inventory slot id. check = enchants are expected there.
G.SLOTS = {
    { id = 1,  key = "head",     label = "Head",      check = true },
    { id = 2,  key = "neck",     label = "Neck" },
    { id = 3,  key = "shoulder", label = "Shoulder",  check = true },
    { id = 15, key = "back",     label = "Back",      check = true },
    { id = 5,  key = "chest",    label = "Chest",     check = true },
    { id = 9,  key = "wrist",    label = "Wrist",     check = true },
    { id = 10, key = "hands",    label = "Hands",     check = true },
    { id = 6,  key = "waist",    label = "Waist" },
    { id = 7,  key = "legs",     label = "Legs",      check = true },
    { id = 8,  key = "feet",     label = "Feet",      check = true },
    { id = 11, key = "ring1",    label = "Ring 1" },
    { id = 12, key = "ring2",    label = "Ring 2" },
    { id = 13, key = "trinket1", label = "Trinket 1" },
    { id = 14, key = "trinket2", label = "Trinket 2" },
    { id = 16, key = "mainhand", label = "Main hand", check = true },
    { id = 17, key = "offhand",  label = "Off hand",  check = true },
    { id = 18, key = "ranged",   label = "Ranged",    check = true },
}
G.BYKEY = {}
for _, s in ipairs(G.SLOTS) do G.BYKEY[s.key] = s end

-- Is this slot one the user wants checked? (Settings on the Gear page; all on by default.)
function G.Checking(key)
    local t = ns.db and ns.db.gearCheck
    return not (type(t) == "table" and t[key] == false)
end

function G.SetChecking(key, on)
    if not ns.db then return end
    ns.db.gearCheck = type(ns.db.gearCheck) == "table" and ns.db.gearCheck or {}
    ns.db.gearCheck[key] = on and true or false
end

-- "|Hitem:ID:ENCHANT:..." -> item id, enchant id (0 = none)
function G.ParseLink(link)
    if type(link) ~= "string" then return nil, 0 end
    local id, ench = string.match(link, "item:(%d+):(%-?%d*)")
    return tonumber(id), tonumber(ench) or 0
end

local BOW, GUN, XBOW = 2, 3, 18
-- Can this item be enchanted in this slot? Weapons and shields in the hand slots, scope-able ranged weapons.
local function enchantable(slot, link)
    local key = slot.key
    if not slot.check then return false end
    if key == "mainhand" or key == "offhand" or key == "ranged" then
        local getInfo = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
        local classID, subID
        if type(getInfo) == "function" then
            local ok, _, _, _, _, _, c, s = pcall(getInfo, link)
            if ok then classID, subID = c, s end
        end
        if key == "ranged" then
            return classID == 2 and (subID == BOW or subID == GUN or subID == XBOW)
        end
        if classID == nil then return true end
        if key == "mainhand" then return classID == 2 end
        return classID == 2 or (classID == 4 and subID == 6)
    end
    return true
end

-- Name of the enchant on an item slot, read from the tooltip (nil when it cannot be read).
local scanTip
local function enchantName(unit, slotId)
    if C_TooltipInfo and C_TooltipInfo.GetInventoryItem then
        local ok, data = pcall(C_TooltipInfo.GetInventoryItem, unit, slotId)
        if ok and type(data) == "table" and type(data.lines) == "table" then
            local want = Enum and Enum.TooltipDataLineType and Enum.TooltipDataLineType.ItemEnchantmentPermanent
            for _, line in ipairs(data.lines) do
                local text = safe(line.leftText)
                if type(text) == "string" and want and line.type == want then
                    return (string.gsub(text, "^Enchanted:%s*", ""))
                end
            end
            for _, line in ipairs(data.lines) do                         -- no typed line: first plain green line
                local text, col = safe(line.leftText), line.leftColor
                if type(text) == "string" and type(col) == "table" and (col.g or 0) > 0.9 and (col.r or 1) < 0.2 and (col.b or 1) < 0.2
                    and not string.find(text, "^Equip") and not string.find(text, "^Use") and not string.find(text, "^Chance")
                    and not string.find(text, "^Set") and not string.find(text, "%(%d+/%d+%)") and not string.find(text, "^%(") then
                    return (string.gsub(text, "^Enchanted:%s*", ""))
                end
            end
            return nil
        end
    end
    if not scanTip and CreateFrame then
        local ok, tip = pcall(CreateFrame, "GameTooltip", "YessirRaidToolsGearTip", nil, "GameTooltipTemplate")
        if ok then scanTip = tip end
    end
    if scanTip and scanTip.SetInventoryItem then
        local ok = pcall(function()
            scanTip:SetOwner(UIParent, "ANCHOR_NONE")
            scanTip:ClearLines()
            scanTip:SetInventoryItem(unit, slotId)
        end)
        if ok then
            for i = 2, (tonumber(scanTip:NumLines()) or 0) do
                local fs = _G["YessirRaidToolsGearTipTextLeft" .. i]
                local text = fs and safe(fs:GetText())
                if type(text) == "string" then
                    local r, g, b = fs:GetTextColor()
                    if g and g > 0.9 and r < 0.2 and b < 0.2 and not string.find(text, "^Equip") and not string.find(text, "^Use")
                        and not string.find(text, "^Chance") and not string.find(text, "^Set") and not string.find(text, "%(%d+/%d+%)") then
                        return text
                    end
                end
            end
        end
    end
    return nil
end

-- Item quality (0 poor .. 6 artifact) for a link; nil while the game has not loaded the item yet.
local QUALITY_HEX = { [0] = "9d9d9d", "ffffff", "1eff00", "0070dd", "a335ee", "ff8000", "e6cc80", "00ccff" }
function G.QualityOf(link)
    local getInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    if type(getInfo) == "function" and type(link) == "string" then
        local ok, _, _, q = pcall(getInfo, link)
        if ok and type(q) == "number" then return q end
    end
    local color = type(link) == "string" and string.match(link, "|c%x%x(%x%x%x%x%x%x)")
    if color then
        for q, hex in pairs(QUALITY_HEX) do if hex == string.lower(color) then return q end end
    end
    return nil
end

function G.QualityHex(q)
    if q == nil then return nil end
    local c = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
    if c and c.hex then return string.gsub(c.hex, "^|c", "") end
    local hex = QUALITY_HEX[q]
    return hex and ("ff" .. hex) or nil
end

local function readSlots(unit)
    local slots, items = {}, 0
    for _, slot in ipairs(G.SLOTS) do
        local link = safe(GetInventoryItemLink(unit, slot.id))
        if type(link) == "string" then
            items = items + 1
            local itemId, ench = G.ParseLink(link)
            local rec = { link = link, itemId = itemId, enchant = ench, enchantable = enchantable(slot, link), quality = G.QualityOf(link) }
            if rec.quality == nil and itemId and C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, itemId) end
            if ench and ench ~= 0 then
                rec.enchantName = enchantName(unit, slot.id) or ("Enchant #" .. ench)
            end
            slots[slot.id] = rec
        end
    end
    return slots, items
end

-- Missing enchants for a record, using the slots the user chose to check.
-- Returns list of slot labels, and the number of slots that were checked.
function G.Missing(rec)
    local out, checked = {}, 0
    if not rec or not rec.slots then return out, checked end
    for _, slot in ipairs(G.SLOTS) do
        local s = rec.slots[slot.id]
        if s and s.enchantable and G.Checking(slot.key) then
            checked = checked + 1
            if (s.enchant or 0) == 0 then out[#out + 1] = slot.label end
        end
    end
    return out, checked
end

-- ------------------------------------------------------------------ scanning
local queue, current, token = {}, nil, 0
G.scanning = false

-- A page that fails to paint must never stop a scan; the first error is printed so it can be reported.
local reported = false
local function changed()
    if not ns.RefreshGear then return end
    local ok, err = pcall(ns.RefreshGear)
    if not ok and not reported then
        reported = true
        ns.Print("Gear page error: " .. tostring(err))
    end
end

local function after(t, f)
    if C_Timer and C_Timer.After then C_Timer.After(t, f) else f() end
end

local function store(c, state, slots, items)
    local old = G.data[c.name]
    G.data[c.name] = {
        name = c.name, display = c.display, class = c.class, unit = c.unit, state = state,
        slots = slots or (state == "ok" and {} or (old and old.slots) or nil),
        items = items or (old and old.items) or 0,
        time = (GetTime and GetTime()) or 0,
        scannedBefore = old and old.scanned or false,
        scanned = (state == "ok") or (old and old.scanned) or false,
    }
end

local next_
local function finishCurrent(state, slots, items)
    local c = current
    current = nil
    if c then store(c.entry, state, slots, items) end
    changed()
    after(0.7, next_)
end

next_ = function()
    if current then return end
    local entry = table.remove(queue, 1)
    if not entry then
        G.scanning = false
        changed()
        return
    end
    local unit = entry.unit
    if not unit then store(entry, "range") changed() return next_() end
    if UnitIsUnit and UnitIsUnit(unit, "player") then
        local slots, items = readSlots("player")
        store(entry, "ok", slots, items)
        changed()
        return next_()
    end
    if UnitIsConnected and safe(UnitIsConnected(unit)) == false then store(entry, "offline") changed() return next_() end
    -- Forever has no inspect range limit, so nobody is skipped for being far away; no answer = timeout.
    if UnitExists and not safe(UnitExists(unit)) then store(entry, "range") changed() return next_() end
    token = token + 1
    local mine = token
    current = { entry = entry, unit = unit, guid = UnitGUID and safe(UnitGUID(unit)), token = mine }
    NotifyInspect(unit)
    after(3, function()
        if current and current.token == mine then
            if ClearInspectPlayer then ClearInspectPlayer() end
            finishCurrent("timeout")
        end
    end)
end

-- INSPECT_READY(guid): the gear of the player we asked about can be read now.
function G.OnInspectReady(guid)
    if not current then return end
    guid = safe(guid)
    if current.guid and guid and guid ~= current.guid then return end
    local unit = current.unit
    local slots, items = readSlots(unit)
    if ClearInspectPlayer then ClearInspectPlayer() end
    if items == 0 then finishCurrent("timeout") else finishCurrent("ok", slots, items) end
end

-- onlyMissing: only people not scanned successfully yet (no answer, offline, ...).
function G.Scan(onlyMissing)
    if (not onlyMissing or not G.scanning) then queue = {} end
    local group = ns.ReadGroup()
    local added = 0
    for _, c in ipairs(group) do
        local rec = G.data[c.name]
        if not onlyMissing or not rec or rec.state ~= "ok" then
            queue[#queue + 1] = c
            added = added + 1
            if not rec then store(c, "pending") end
        end
    end
    if added == 0 then ns.Print("Nothing to scan.") return 0 end
    G.scanning = true
    changed()
    next_()
    return added
end

-- Forget people who are no longer in the group.
function G.Prune()
    local here = {}
    for _, c in ipairs(ns.ReadGroup()) do here[c.name] = true end
    for k in pairs(G.data) do if not here[k] then G.data[k] = nil end end
end

function G.Report()
    G.Prune()
    local n, bad = 0, 0
    for _, c in ipairs(ns.ReadGroup()) do
        local rec = G.data[c.name]
        if rec and rec.state == "ok" then
            n = n + 1
            local miss = G.Missing(rec)
            if #miss > 0 then
                bad = bad + 1
                ns.Print(c.display .. ": missing " .. table.concat(miss, ", "))
            end
        end
    end
    ns.Print(string.format("Gear check: %d scanned, %d with missing enchants.", n, bad))
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("INSPECT_READY")
pcall(ev.RegisterEvent, ev, "GET_ITEM_INFO_RECEIVED")
local repaintQueued = false
ev:SetScript("OnEvent", function(_, event, guid)
    if event == "INSPECT_READY" then
        G.OnInspectReady(guid)
    elseif event == "GET_ITEM_INFO_RECEIVED" and not repaintQueued then
        repaintQueued = true                       -- item data arrived: repaint once so rarity colours appear
        after(0.5, function() repaintQueued = false changed() end)
    end
end)
