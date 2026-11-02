-- Buffs.lua: when a ready check starts, a small popup shows which raid buffs you have and which are missing.
-- Buffs are matched by spell id (any rank) and by the buff's name (English client names), so a rank we do not list
-- still counts. Extra buffs of your own can be added by spell id on the Buffs page.
local addonName, ns = ...

local B = {}
ns.Buffs = B

local function safe(v)
    if type(issecretvalue) == "function" and issecretvalue(v) then return nil end
    return v
end

-- key, label, name fragments (lowercase, plain text), known spell ids (all ranks), on by default
B.CATEGORIES = {
    { key = "stamina",   label = "Stamina (Fortitude)",      names = { "power word: fortitude", "prayer of fortitude" },
      ids = { 1243, 1244, 1245, 2791, 10937, 10938, 21562, 21564 }, on = true },
    { key = "intellect", label = "Intellect (Arcane)",       names = { "arcane intellect", "arcane brilliance" },
      ids = { 1459, 1460, 1461, 10156, 10157, 23028 }, on = true },
    { key = "stats",     label = "Stats (Mark of the Wild)", names = { "mark of the wild", "gift of the wild" },
      ids = { 1126, 5232, 6756, 5234, 8907, 9884, 9885, 21849, 21850 }, on = true },
    { key = "spirit",    label = "Spirit (Divine Spirit)",   names = { "divine spirit", "prayer of spirit" },
      ids = { 14752, 14818, 14819, 27841, 27681 }, on = true },
    { key = "shadow",    label = "Shadow Protection",        names = { "shadow protection", "prayer of shadow protection" },
      ids = { 976, 10957, 10958, 27683 }, on = false },
    { key = "blessing",  label = "Paladin blessing",         names = { "blessing of", "greater blessing of" }, ids = {}, on = true },
    { key = "food",      label = "Well Fed",                 names = { "well fed" }, ids = {}, on = true },
    { key = "flask",     label = "Flask",                    names = { "flask of" }, ids = {}, on = true },
}
B.BYKEY = {}
for _, c in ipairs(B.CATEGORIES) do B.BYKEY[c.key] = c end

local function db() return ns.db or {} end

function B.Enabled() return db().buffsOn ~= false end

function B.CategoryOn(key)
    local t = db().buffCats
    if type(t) == "table" and t[key] ~= nil then return t[key] and true or false end
    local c = B.BYKEY[key]
    return c and c.on or false
end

function B.SetCategory(key, on)
    if not ns.db then return end
    ns.db.buffCats = type(ns.db.buffCats) == "table" and ns.db.buffCats or {}
    ns.db.buffCats[key] = on and true or false
end

-- ---------------------------------------------------------------- your own list of spell ids
function B.SpellName(id)
    local name
    if C_Spell and C_Spell.GetSpellName then name = safe(C_Spell.GetSpellName(id)) end
    if not name and GetSpellInfo then
        local n = GetSpellInfo(id)
        if type(n) == "table" then n = n.name end
        name = safe(n)
    end
    return type(name) == "string" and name or nil
end

function B.CustomList()
    local t = db().buffCustom
    local out = {}
    if type(t) == "table" then
        for id, name in pairs(t) do out[#out + 1] = { id = tonumber(id) or id, name = name } end
    end
    table.sort(out, function(a, b) return a.id < b.id end)
    return out
end

function B.AddCustom(id)
    id = tonumber(id)
    if not id or id < 1 or id ~= math.floor(id) then return false, "Type a spell id (a number)." end
    if not ns.db then return false, "Not loaded yet." end
    ns.db.buffCustom = type(ns.db.buffCustom) == "table" and ns.db.buffCustom or {}
    if ns.db.buffCustom[id] then return false, "That spell id is already in the list." end
    ns.db.buffCustom[id] = B.SpellName(id) or ("Spell " .. id)
    return true, ns.db.buffCustom[id]
end

function B.RemoveCustom(id)
    if ns.db and type(ns.db.buffCustom) == "table" then ns.db.buffCustom[tonumber(id) or id] = nil end
end

-- ---------------------------------------------------------------- reading your buffs
function B.PlayerBuffs()
    local out = {}
    if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
        for i = 1, 80 do
            local ok, data = pcall(C_UnitAuras.GetAuraDataByIndex, "player", i, "HELPFUL")
            if not ok or type(data) ~= "table" then break end
            out[#out + 1] = { name = safe(data.name), id = safe(data.spellId) }
        end
    elseif UnitBuff then
        for i = 1, 80 do
            local r = { pcall(UnitBuff, "player", i) }
            if not r[1] or r[2] == nil then break end
            out[#out + 1] = { name = safe(r[2]), id = safe(r[11]) }
        end
    end
    return out
end

local function has(buffs, c)
    for _, b in ipairs(buffs) do
        local lname = type(b.name) == "string" and string.lower(b.name) or nil
        for _, id in ipairs(c.ids or {}) do
            if b.id == id then return true end
        end
        if lname then
            for _, frag in ipairs(c.names or {}) do
                if string.find(lname, frag, 1, true) then return true end
            end
        end
    end
    return false
end

-- Returns a list of { label, ok } in display order, and the number missing.
function B.Check()
    local buffs = B.PlayerBuffs()
    local rows, missing = {}, 0
    for _, c in ipairs(B.CATEGORIES) do
        if B.CategoryOn(c.key) then
            local ok = has(buffs, c)
            rows[#rows + 1] = { label = c.label, ok = ok }
            if not ok then missing = missing + 1 end
        end
    end
    for _, e in ipairs(B.CustomList()) do
        local c = { ids = { e.id }, names = {} }
        local n = B.SpellName(e.id) or e.name
        if type(n) == "string" then c.names = { string.lower(n) } end
        -- a custom buff matches its exact id, or its exact name (another rank of the same spell)
        local ok = false
        for _, b in ipairs(buffs) do
            if b.id == e.id or (type(b.name) == "string" and type(n) == "string" and string.lower(b.name) == string.lower(n)) then ok = true break end
        end
        rows[#rows + 1] = { label = tostring(n or e.name), ok = ok, custom = true }
        if not ok then missing = missing + 1 end
    end
    return rows, missing
end

-- ---------------------------------------------------------------- popup
local frame, gen = nil, 0
local LINE = 16

local function build()
    local W, C = ns.W, ns.W.C
    frame = W.Box(UIParent, C.bg, C.border, "YessirRaidToolsBuffs")
    frame:SetFrameStrata("DIALOG")
    frame:SetSize(280, 80)
    frame:SetPoint("TOP", UIParent, "TOP", 0, -150)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:SetClampedToScreen(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", function() frame:StartMoving() end)
    frame:SetScript("OnDragStop", function() frame:StopMovingOrSizing() end)
    frame.bar = frame:CreateTexture(nil, "OVERLAY")
    frame.bar:SetPoint("TOPLEFT", 1, -1)
    frame.bar:SetPoint("TOPRIGHT", -1, -1)
    frame.bar:SetHeight(2)
    W.OnAccent(function() local r, g, b = W.Accent() frame.bar:SetColorTexture(r, g, b, 1) end)
    frame.title = W.Text(frame, 12, C.text)
    frame.title:SetPoint("TOPLEFT", 12, -10)
    frame.lines = {}
    for i = 1, 24 do
        local l = W.Text(frame, 11, C.text)
        l:SetPoint("TOPLEFT", 12, -30 - (i - 1) * LINE)
        local s = W.Text(frame, 11, C.dim)
        s:SetPoint("TOPRIGHT", -12, -30 - (i - 1) * LINE)
        s:SetJustifyH("RIGHT")
        frame.lines[i] = { l = l, s = s }
    end
    local close = CreateFrame("Button", nil, frame)
    close:SetSize(20, 20)
    close:SetPoint("TOPRIGHT", -4, -4)
    close.text = W.Text(close, 12, C.dim)
    close.text:SetPoint("CENTER", 0, 0)
    close.text:SetText("X")
    close:SetScript("OnClick", function() frame:Hide() end)
    frame:Hide()
end

local readyCheckUp = false

-- force: show even when everything is fine (the Test button, which hides itself after a few seconds)
function B.Show(force)
    if not ns.W then return end
    local rows, missing = B.Check()
    if #rows == 0 then return end
    if missing == 0 and not force and not db().buffsAlways then return end
    if not frame then build() end
    B.Paint(rows, missing)
    frame:Show()
    gen = gen + 1
    local mine = gen
    if C_Timer and C_Timer.After then
        C_Timer.After(force and 10 or 40, function() if mine == gen and frame then frame:Hide() end end)   -- safety net only
    end
end

-- Fill the popup from a check result.
function B.Paint(rows, missing)
    if not frame then return end
    local shown = math.min(#rows, #frame.lines)
    frame.title:SetText(missing == 0 and "Ready check: all buffs on" or ("Ready check: |cfff25252" .. missing .. " missing|r"))
    for i = 1, #frame.lines do
        local r, ln = rows[i], frame.lines[i]
        if r and i <= shown then
            ln.l:SetText(r.label)
            ln.s:SetText(r.ok and "|cff40d973ok|r" or "|cfff25252MISSING|r")
        else
            ln.l:SetText("")
            ln.s:SetText("")
        end
    end
    frame:SetHeight(40 + shown * LINE)
end

-- Your buffs changed while the popup is up: check again so MISSING turns to ok (or back).
function B.Repaint()
    if not frame or not frame:IsShown() then return end
    local rows, missing = B.Check()
    if #rows > 0 then B.Paint(rows, missing) end
end

-- Buff changes are only watched while a ready check is up.
local watcher, repaintPending = nil, false
local function watch(on)
    if not watcher and CreateFrame then
        watcher = CreateFrame("Frame")
        watcher:SetScript("OnEvent", function()
            if repaintPending then return end
            repaintPending = true
            local function go() repaintPending = false B.Repaint() end
            if C_Timer and C_Timer.After then C_Timer.After(0.2, go) else go() end
        end)
    end
    if not watcher then return end
    if on then
        if watcher.RegisterUnitEvent then watcher:RegisterUnitEvent("UNIT_AURA", "player") else watcher:RegisterEvent("UNIT_AURA") end
    else
        watcher:UnregisterEvent("UNIT_AURA")
    end
end
B.watching = watch

function B.Hide()
    gen = gen + 1
    if frame then frame:Hide() end
    if B.watching then B.watching(false) end
end

-- The popup lives exactly as long as the ready check: it goes when the check finishes or when you answer it.
function B.OnReadyCheck()
    readyCheckUp = true
    if not B.Enabled() then return end
    B.Show(false)
    watch(true)
end

function B.OnReadyCheckConfirm(unit)
    if not readyCheckUp then return end
    unit = safe(unit)
    local me = unit == "player" or (unit and UnitIsUnit and safe(UnitIsUnit(unit, "player")) == true)
    if me then B.Hide() end
end

function B.OnReadyCheckFinished()
    readyCheckUp = false
    watch(false)
    B.Hide()
end

-- /yrt buffs report: print to chat
function B.Report()
    local rows, missing = B.Check()
    if #rows == 0 then ns.Print("No buffs are being checked.") return end
    local bad = {}
    for _, r in ipairs(rows) do if not r.ok then bad[#bad + 1] = r.label end end
    if #bad == 0 then ns.Print("All checked buffs are on.") else ns.Print("Missing: " .. table.concat(bad, ", ")) end
end
