-- BRez.lua: battle resurrection tracker. Shows the shared pool when the game reports one, otherwise lists
-- the druids in your group with their Rebirth cooldown (seen from their spell casts). Rebirth is not shared.
local addonName, ns = ...

local B = {}
ns.BRez = B

local SPELLS = {
    [20484] = { class = "DRUID", name = "Rebirth", cd = 600 },
}
B.SPELLS = SPELLS
local CLASS_SPELL = { DRUID = 20484 }

local used = {}      -- [lowercase name] = GetTime() when their res was seen
local frame

local function now() return (GetTime and GetTime()) or 0 end
local function db() return ns.db or {} end
function B.ShowOn() return db().brezShow ~= false end
function B.Locked() return db().brezLock == true end
function B.RaidOnly() return db().brezRaidOnly == true end

local function secret(v) return issecretvalue and issecretvalue(v) end

-- Shared pool, if this client has one: { cur, max, left } or nil.
function B.Pool()
    local fn = C_Spell and C_Spell.GetSpellCharges
    local info
    if fn then
        local ok, r = pcall(fn, 20484)
        if ok then info = r end
    elseif GetSpellCharges then
        local ok, c, m, start, dur = pcall(GetSpellCharges, 20484)
        if ok and c then info = { currentCharges = c, maxCharges = m, cooldownStartTime = start, cooldownDuration = dur } end
    end
    if type(info) ~= "table" then return nil end
    local c, m = info.currentCharges, info.maxCharges
    if secret(c) or secret(m) or type(c) ~= "number" or type(m) ~= "number" or m <= 1 then return nil end
    local left
    if type(info.cooldownStartTime) == "number" and type(info.cooldownDuration) == "number" and info.cooldownDuration > 0 and c < m then
        left = math.max(0, info.cooldownStartTime + info.cooldownDuration - now())
    end
    return { cur = c, max = m, left = left }
end

function B.OnCast(name, spellId)
    local s = SPELLS[spellId]
    if not s or type(name) ~= "string" then return end
    used[string.lower(ns.BaseName and ns.BaseName(name) or name)] = now()
    B.Repaint()
end

function B.OnEncounterStart() end
function B.OnEncounterEnd()
    used = {}          -- every boss gives the druids their Rebirth back
    B.Repaint()
end

local function selfLeft(sid)
    local start, dur
    if C_Spell and C_Spell.GetSpellCooldown then
        local ok, i = pcall(C_Spell.GetSpellCooldown, sid)
        if ok and type(i) == "table" then start, dur = i.startTime, i.duration end
    elseif GetSpellCooldown then
        local ok, a, b = pcall(GetSpellCooldown, sid)
        if ok then start, dur = a, b end
    end
    if secret(start) or secret(dur) or type(start) ~= "number" or type(dur) ~= "number" or dur <= 2 then return nil end
    return math.max(0, start + dur - now())
end

-- One row per druid in the group: { name, class, spell, state = "ready"|"cd", left }
function B.Rows()
    local out = {}
    for _, c in ipairs(ns.ReadGroup()) do
        local sid = CLASS_SPELL[c.class or ""]
        if sid then
            local s = SPELLS[sid]
            local left = 0
            local t = used[c.name]
            if t then left = math.max(0, s.cd - (now() - t)) end
            if c.unit == "player" or (c.unit and UnitIsUnit and UnitIsUnit(c.unit, "player")) then
                local l = selfLeft(sid)
                if l then left = l end
            end
            if c.online == false then
                out[#out + 1] = { name = c.display, class = c.class, spell = s.name, state = "offline", left = 0 }
            else
                out[#out + 1] = { name = c.display, class = c.class, spell = s.name, state = left > 0 and "cd" or "ready", left = left }
            end
        end
    end
    table.sort(out, function(a, b)
        if a.state ~= b.state then return a.state == "ready" end
        return a.name < b.name
    end)
    return out
end

local function fmt(sec) sec = math.ceil(sec) return string.format("%d:%02d", math.floor(sec / 60), sec % 60) end

local ICON_FALLBACK = "Interface\\Icons\\Spell_Nature_Reincarnation"
local MIN_SIZE, MAX_SIZE, DEF_SIZE = 28, 128, 48
function B.Size() return math.max(MIN_SIZE, math.min(MAX_SIZE, tonumber(db().brezSize) or DEF_SIZE)) end

local function spellIcon()
    local tex
    if C_Spell and C_Spell.GetSpellTexture then
        local ok, t = pcall(C_Spell.GetSpellTexture, 20484)
        if ok then tex = t end
    elseif GetSpellTexture then
        local ok, t = pcall(GetSpellTexture, 20484)
        if ok then tex = t end
    end
    if secret(tex) or not tex then return ICON_FALLBACK end
    return tex
end

local function applySize(f, size)
    f:SetSize(size, size)
    f.names:SetFont(ns.W.FONT, math.max(9, math.min(18, math.floor(size * 0.26 + 0.5))), "OUTLINE")
    f.count:SetFont(ns.W.FONT, math.max(10, math.min(26, math.floor(size * 0.34 + 0.5))), "OUTLINE")
end

local function build()
    local W = ns.W
    local C = W.C
    local f = W.Box(UIParent, { 0, 0, 0, 0.55 }, C.border, "YessirRaidToolsBRez")
    f:SetFrameStrata("MEDIUM")
    f:SetMovable(true)
    f:EnableMouse(true)
    f:SetClampedToScreen(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function() if not B.Locked() then f:StartMoving() end end)
    f:SetScript("OnDragStop", function()
        f:StopMovingOrSizing()
        local point, _, relPoint, x, y = f:GetPoint()
        if ns.db and type(x) == "number" then ns.db.brezPos = { point = point, relPoint = relPoint, x = x, y = y } end
    end)
    f.icon = f:CreateTexture(nil, "ARTWORK")
    f.icon:SetPoint("TOPLEFT", 1, -1)
    f.icon:SetPoint("BOTTOMRIGHT", -1, 1)
    f.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    f.icon:SetTexture(spellIcon())
    f.count = W.Text(f, 14, C.text, "OUTLINE")
    f.count:SetPoint("BOTTOMRIGHT", -3, 3)
    f.count:SetJustifyH("RIGHT")
    f.names = W.Text(f, 11, C.text, "OUTLINE")
    f.names:SetPoint("TOP", f, "BOTTOM", 0, -3)
    f.names:SetJustifyH("CENTER")
    f.names:SetJustifyV("TOP")
    -- resize grip (bottom right of the icon, only while unlocked)
    local grip = CreateFrame("Button", nil, f)
    grip:SetSize(14, 14)
    grip:SetPoint("BOTTOMRIGHT", 0, 0)
    grip:SetFrameLevel(f:GetFrameLevel() + 5)
    for k = 1, 3 do
        local t = grip:CreateTexture(nil, "OVERLAY")
        t:SetSize(2, 2 + k * 3)
        t:SetPoint("BOTTOMRIGHT", -2 - (3 - k) * 3, 2)
        t:SetColorTexture(1, 1, 1, 0.8)
    end
    grip:SetScript("OnMouseDown", function()
        local x0, y0 = GetCursorPosition()
        local s0 = B.Size()
        local es = f:GetEffectiveScale()
        grip:SetScript("OnUpdate", function()
            local x, y = GetCursorPosition()
            if not x then return end
            local d = math.max((x - x0), (y0 - y)) / es
            local size = math.floor(math.max(MIN_SIZE, math.min(MAX_SIZE, s0 + d)) + 0.5)
            if size ~= (ns.db and ns.db.brezSize) then
                if ns.db then ns.db.brezSize = size end
                applySize(f, size)
            end
        end)
    end)
    grip:SetScript("OnMouseUp", function()
        grip:SetScript("OnUpdate", nil)
        B.Repaint()
    end)
    grip:SetScript("OnHide", function() grip:SetScript("OnUpdate", nil) end)
    f.grip = grip
    f:SetScript("OnEnter", function()
        if not GameTooltip then return end
        if (InCombatLockdown and InCombatLockdown()) or (UnitAffectingCombat and UnitAffectingCombat("player")) then return end
        GameTooltip:SetOwner(f, "ANCHOR_RIGHT")
        GameTooltip:AddLine("Battle res (Rebirth)")
        local rows = B.Rows()
        if #rows == 0 then GameTooltip:AddLine("No druids in your group", 0.6, 0.6, 0.6)
        else
            for _, r in ipairs(rows) do
                local st = r.state == "ready" and "ready" or (r.state == "cd" and fmt(r.left)) or "offline"
                GameTooltip:AddDoubleLine(r.name, st, 1, 1, 1, r.state == "ready" and 0.25 or 1, r.state == "ready" and 0.85 or 0.4, r.state == "ready" and 0.45 or 0.35)
            end
        end
        if not B.Locked() then GameTooltip:AddLine("Drag to move. Drag the corner to resize.", 0.5, 0.5, 0.5) end
        GameTooltip:Show()
    end)
    f:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    applySize(f, B.Size())
    local pos = db().brezPos
    f:ClearAllPoints()
    if pos and pos.point then f:SetPoint(pos.point, UIParent, pos.relPoint or pos.point, pos.x or 0, pos.y or 0)
    else f:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -260, -200) end
    f:Hide()
    return f
end

-- Puts the tracker back at its default spot and size (and shows it).
function B.ResetPosition()
    if ns.db then ns.db.brezPos = nil ns.db.brezSize = nil end
    if frame then
        frame:ClearAllPoints()
        frame:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -260, -200)
        applySize(frame, DEF_SIZE)
    end
    B.Repaint()
end

local ticker, startTicker, stopTicker
function B.Repaint()
    if not ns.W then return end
    local want = B.ShowOn() and not (B.RaidOnly() and not (IsInRaid and IsInRaid()))
    if not want then
        if frame then frame:Hide() end
        stopTicker()
        return
    end
    if not frame then frame = build() end
    local pool = B.Pool()
    local rows = B.Rows()
    local ready, soonest = {}, nil
    for _, r in ipairs(rows) do
        if r.state == "ready" then
            local hex = (ns.ClassHex and ns.ClassHex(r.class)) or "ffffff"
            ready[#ready + 1] = "|cff" .. hex .. r.name .. "|r"
        elseif r.state == "cd" and (not soonest or r.left < soonest) then soonest = r.left end
    end
    local canCast = #ready > 0 or (pool and pool.cur > 0)
    frame.icon:SetDesaturated(not canCast)               -- grey when no druid can res right now (or no druids at all)
    frame.icon:SetVertexColor(canCast and 1 or 0.7, canCast and 1 or 0.7, canCast and 1 or 0.7)
    frame.names:SetText(table.concat(ready, "\n"))
    local ct = ""
    if pool then ct = pool.cur .. "/" .. pool.max
    elseif #ready > 1 then ct = tostring(#ready)
    elseif #ready == 0 and soonest then ct = fmt(soonest) end
    frame.count:SetText(ct)
    if frame.grip then if B.Locked() then frame.grip:Hide() else frame.grip:Show() end end
    frame:Show()
    startTicker()
end

-- A group member finished casting a spell (the combat log cannot be used by addons here).
function B.OnUnitCast(unit, spellId)
    if secret(unit) or secret(spellId) or type(unit) ~= "string" or not SPELLS[spellId] then return end
    if not (unit == "player" or string.match(unit, "^raid%d+$") or string.match(unit, "^party%d+$")) then return end
    local name = UnitName and UnitName(unit)
    if secret(name) or type(name) ~= "string" then return end
    B.OnCast(name, spellId)
end

-- A 1 second ticker runs only while the tracker is on screen (cooldowns count down); the per-frame OnUpdate is gone.
function stopTicker() if ticker then ticker:Cancel() ticker = nil end end
function startTicker()
    if ticker or not (C_Timer and C_Timer.NewTicker) then return end
    ticker = C_Timer.NewTicker(1, function()
        if frame and frame:IsShown() then B.Repaint() else stopTicker() end
    end)
end
B.StartTicker, B.StopTicker = startTicker, stopTicker
function B.Frame() return frame end

-- Cast events from every raid member are only listened to while I am in a group.
local ev = CreateFrame("Frame")
local casting = false
local function castWatch()
    local want = (IsInGroup and IsInGroup()) and B.ShowOn()
    if want and not casting then
        pcall(ev.RegisterEvent, ev, "UNIT_SPELLCAST_SUCCEEDED") casting = true
    elseif not want and casting then
        pcall(ev.UnregisterEvent, ev, "UNIT_SPELLCAST_SUCCEEDED") casting = false
    end
end
B.CastWatch = castWatch

ev:SetScript("OnEvent", function(_, event, unit, _, spellId)
    if event == "UNIT_SPELLCAST_SUCCEEDED" then
        if secret(spellId) or not SPELLS[spellId] then return end     -- this event fires for every unit; drop the rest at once
        B.OnUnitCast(unit, spellId)
    else castWatch() B.Repaint() end
end)
for _, e in ipairs({ "GROUP_ROSTER_UPDATE", "PLAYER_ENTERING_WORLD" }) do pcall(ev.RegisterEvent, ev, e) end
castWatch()
