-- BRez.lua: battle resurrection tracker. Shows the shared pool when the game reports one, otherwise lists
-- the druids in your group with their Rebirth cooldown (seen from their spell casts). Rebirth is not shared.
local addonName, ns = ...

local B = {}
ns.BRez = B

local SPELLS = {
    [20484] = { class = "DRUID", name = "Rebirth", cd = 1800 },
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
-- where the druid names go: "hidden", "bottom" (under the icon, the default), "right", "left" or "top"
local NAME_MODES = { hidden = true, bottom = true, right = true, left = true, top = true }
function B.NamesMode()
    local m = db().brezNames
    return NAME_MODES[m] and m or "bottom"
end
function B.CallOn() return db().brezCall ~= false end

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

function B.OnCast(name, spellId, unit)
    local s = SPELLS[spellId]
    if not s or type(name) ~= "string" then return end
    local key
    if unit and ns.ReadGroup then
        for _, c in ipairs(ns.ReadGroup()) do
            if c.unit == unit or (c.unit and UnitIsUnit and UnitIsUnit(c.unit, unit)) then key = c.name break end
        end
    end
    local k = key or string.lower(ns.BaseName and ns.BaseName(name) or name)
    used[k] = now()
    if B.Persist then B.Persist() end
    B.Repaint()
    if B.Share then B.ShareSeen(k, unit) end
end

-- Rebirth keeps its full 30 minute cooldown after it is used: nothing resets it, not even the end of a boss fight.
function B.OnEncounterStart() end
function B.OnEncounterEnd() end

local function selfLeft(sid)
    local start, dur
    if C_Spell and C_Spell.GetSpellCooldown then
        local ok, i = pcall(C_Spell.GetSpellCooldown, sid)
        if ok and type(i) == "table" then start, dur = i.startTime, i.duration end
    elseif GetSpellCooldown then
        local ok, a, b = pcall(GetSpellCooldown, sid)
        if ok then start, dur = a, b end
    end
    if secret(start) or secret(dur) or type(start) ~= "number" or type(dur) ~= "number" then return nil end
    if dur == 0 then return 0 end                      -- the game says it is ready
    if dur <= 2 then return nil end                    -- only the global cooldown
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
                out[#out + 1] = { name = c.display, key = c.name, unit = c.unit, class = c.class, spell = s.name, state = "offline", left = 0 }
            else
                out[#out + 1] = { name = c.display, key = c.name, unit = c.unit, class = c.class, spell = s.name, state = left > 0 and "cd" or "ready", left = left }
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

-- puts the names where the setting says (and hides them when it says hidden)
local function applyNames(f)
    local mode = B.NamesMode()
    if f.namesMode == mode then return end
    f.namesMode = mode
    local n = f.names
    n:ClearAllPoints()
    if mode == "hidden" then n:Hide() return end
    n:Show()
    if mode == "right" then
        n:SetPoint("LEFT", f, "RIGHT", 5, 0) n:SetJustifyH("LEFT") n:SetJustifyV("MIDDLE")
    elseif mode == "left" then
        n:SetPoint("RIGHT", f, "LEFT", -5, 0) n:SetJustifyH("RIGHT") n:SetJustifyV("MIDDLE")
    elseif mode == "top" then
        n:SetPoint("BOTTOM", f, "TOP", 0, 3) n:SetJustifyH("CENTER") n:SetJustifyV("BOTTOM")
    else
        n:SetPoint("TOP", f, "BOTTOM", 0, -3) n:SetJustifyH("CENTER") n:SetJustifyV("TOP")
    end
end
B.ApplyNames = function() if frame then applyNames(frame) end end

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
    f:SetScript("OnMouseDown", function() f.dragged = false end)
    f:SetScript("OnMouseUp", function(_, button)
        if button == "LeftButton" and not f.dragged then B.CallNext() end
    end)
    f:SetScript("OnDragStart", function() if not B.Locked() then f.dragged = true f:StartMoving() end end)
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
    applyNames(f)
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
        GameTooltip:AddLine("Click: call the next druid for the battle res.", 0.5, 0.8, 1)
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

-- ------------------------------------------------------------------ calling the next druid
-- Order: Restoration, Balance (moonkin), a caster-form druid whose spec is unknown, Feral in cat form, Feral in bear form.
local KIND_RANK = { resto = 1, moonkin = 2, caster = 3, cat = 4, bear = 5, other = 6 }
local KIND_LABEL = { resto = "Restoration", moonkin = "Balance", caster = "caster form", cat = "Feral (cat)", bear = "Feral (bear)", other = "druid" }

function B.KindOf(row)
    local unit = row.unit
    local ptype
    if unit and UnitPowerType then
        local ok, p = pcall(UnitPowerType, unit)
        if ok and not secret(p) and type(p) == "number" then ptype = p end
    end
    local spec
    local e = ns.db and ns.db.specs and row.key and ns.db.specs[row.key]
    if e and e.main and type(e.main.spec) == "string" then spec = string.lower(e.main.spec) end
    if spec then
        if string.find(spec, "restoration", 1, true) then return "resto" end
        if string.find(spec, "balance", 1, true) then return "moonkin" end
        if string.find(spec, "guardian", 1, true) then return "bear" end
        if string.find(spec, "(bear)", 1, true) then return "bear" end
        if string.find(spec, "(cat)", 1, true) then return "cat" end
        if string.find(spec, "feral", 1, true) then return ptype == 1 and "bear" or "cat" end
    end
    local role
    if unit and UnitGroupRolesAssigned then
        local ok, r = pcall(UnitGroupRolesAssigned, unit)
        if ok and not secret(r) then role = r end
    end
    if role == "HEALER" then return "resto" end
    if role == "TANK" then return "bear" end
    if ptype == 8 then return "moonkin" end
    if ptype == 3 then return "cat" end
    if ptype == 1 then return "bear" end
    if ptype == 0 then return "caster" end
    return "other"
end

-- the druid who should battle res next, or nil
function B.NextDruid()
    local best, bestRank
    for _, r in ipairs(B.Rows()) do
        local dead = false
        if r.unit and UnitIsDeadOrGhost then
            local ok, d = pcall(UnitIsDeadOrGhost, r.unit)
            dead = ok and not secret(d) and d == true
        end
        if r.state == "ready" and not dead then
            local kind = B.KindOf(r)
            local rank = KIND_RANK[kind] or 6
            if not best or rank < bestRank or (rank == bestRank and r.name < best.name) then best, bestRank = r, rank end
            r.kind = kind
        end
    end
    if best then best.kind = B.KindOf(best) end
    return best
end

-- big text in the middle of the screen
local callFrame
function B.Flash(title, sub, seconds)
    if not CreateFrame or not UIParent then return end
    if not callFrame then
        local cf = CreateFrame("Frame", "YessirRaidToolsBRezCall", UIParent)
        cf:SetFrameStrata("FULLSCREEN_DIALOG")
        cf:SetSize(900, 110)
        cf:SetPoint("CENTER", UIParent, "CENTER", 0, 170)
        cf.title = cf:CreateFontString(nil, "OVERLAY")
        cf.title:SetFont(ns.W.FONT, 38, "OUTLINE")
        cf.title:SetPoint("TOP", 0, 0)
        cf.sub = cf:CreateFontString(nil, "OVERLAY")
        cf.sub:SetFont(ns.W.FONT, 20, "OUTLINE")
        cf.sub:SetPoint("TOP", cf.title, "BOTTOM", 0, -6)
        cf:Hide()
        cf:SetScript("OnUpdate", function(self, elapsed)
            self.t = (self.t or 0) + (elapsed or 0)
            if self.t >= self.dur then self:Hide() return end
            local a = 0.6 + 0.4 * math.abs(math.sin(self.t * 6))
            local left = self.dur - self.t
            if left < 0.7 then a = a * (left / 0.7) end
            self:SetAlpha(a)
        end)
        callFrame = cf
    end
    callFrame.title:SetText(title or "")
    callFrame.sub:SetText(sub or "")
    callFrame.t, callFrame.dur = 0, seconds or 4
    callFrame:SetAlpha(1)
    callFrame:Show()
end

local lastCall = -1e9
function B.CallNext()
    local t = now()
    if t - lastCall < 3 then return end
    lastCall = t
    local d = B.NextDruid()
    if not d then
        if ns.Print then ns.Print("No druid has Rebirth ready right now.") end
        B.Flash("|cffff6060No battle res available|r", "", 2.5)
        return
    end
    local hex = (ns.ClassHex and ns.ClassHex(d.class)) or "ff7d0a"
    local me = (ns.Deaths and ns.Deaths.MyName and ns.Deaths.MyName()) or (UnitName and UnitName("player")) or "?"
    local mine = d.unit == "player" or (d.unit and UnitIsUnit and UnitIsUnit(d.unit, "player"))
    if mine then
        B.Flash("|cff40ff70YOU ARE NEXT FOR BATTLE REZ!|r", "Rebirth is ready", 4)
        return
    end
    B.Flash("Battle res: |cff" .. hex .. d.name .. "|r", "calling them now (" .. (KIND_LABEL[d.kind] or "druid") .. ")", 3)
    local target = (GetUnitName and d.unit and GetUnitName(d.unit, true)) or d.name
    if ns.SendPayload then
        local ok = ns.SendPayload("R", "1;" .. ns.Esc(me), "WHISPER", target, true)
        if ok == false and ns.Print then ns.Print("Could not reach " .. d.name .. " right now.") end
    end
end

-- Somebody in my group clicked the tracker and I am the next druid.
local lastShown = -1e9
ns.OnPayload.R = function(sender, channel, payload)
    if channel ~= "WHISPER" or not B.CallOn() then return end
    local who = string.match(payload or "", "^1;(.*)$")
    if not who then return end
    local key = string.lower(ns.BaseName and ns.BaseName(sender) or sender)
    local inGroup = false
    for _, c in ipairs(ns.ReadGroup()) do if c.name == key then inGroup = true break end end
    if not inGroup then return end
    local t = now()
    if t - lastShown < 5 then return end
    lastShown = t
    who = ns.Unesc(who)
    if #who > 40 then who = string.sub(who, 1, 40) end
    B.Flash("|cff40ff70YOU ARE NEXT FOR BATTLE REZ!|r", "called by " .. who, 4)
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
    applyNames(frame)
    frame.names:SetText(B.NamesMode() == "hidden" and "" or table.concat(ready, "\n"))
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
    B.OnCast(name, spellId, unit)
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

-- ------------------------------------------------------------------ sharing cooldowns with other YRT users
-- Each client only sees the casts that reach it (range, line of sight), and a druid's own client knows its real cooldown. So
-- what I know is sent to the group as "who used Rebirth how many seconds ago", and what I receive is stored the same way as a
-- cast I saw myself. Addon messages are blocked during an encounter, so they wait locally and go out when it ends.
local heard = {}        -- [key] = GetTime() of the last report about that druid that came from someone else
local pending = {}      -- [key] = true: known here, not sent yet
local flushTicker
local lastAnyHeard, lastFull = 0, 0

local function locked() return C_ChatInfo and C_ChatInfo.InChatMessagingLockdown and C_ChatInfo.InChatMessagingLockdown() end

local function myKey()
    for _, c in ipairs(ns.ReadGroup()) do
        if c.unit == "player" or (c.unit and UnitIsUnit and UnitIsUnit(c.unit, "player")) then return c.name end
    end
end

local function stopFlush() if flushTicker then flushTicker:Cancel() flushTicker = nil end end

local function buildPayload(keys)
    local parts, t, me = {}, now(), myKey()
    local cd = SPELLS[20484].cd
    for key in pairs(keys) do
        if key == me then
            -- my own druid: the game's real number, marked "1" so everyone treats it as the final word (ready included)
            local left = selfLeft(20484)
            if left and left > 0 then parts[#parts + 1] = key .. "," .. math.floor(cd - left) .. ",1"
            elseif left == 0 then parts[#parts + 1] = key .. "," .. cd .. ",1"
            elseif used[key] and t - used[key] < cd then parts[#parts + 1] = key .. "," .. math.floor(t - used[key]) .. ",1" end
        elseif used[key] then
            local age = t - used[key]
            if age >= 0 and age < cd then parts[#parts + 1] = key .. "," .. math.floor(age) end
        end
    end
    return table.concat(parts, ";")
end

local function flush()
    if next(pending) == nil then stopFlush() return end
    if not (IsInGroup and IsInGroup()) then pending = {} stopFlush() return end
    if locked() then return end                        -- encounter: the ticker tries again
    local payload = buildPayload(pending)
    pending = {}
    stopFlush()
    if payload ~= "" and ns.SendPayload then ns.SendPayload("b", payload, "GROUP", nil, true) end
end

function B.Share(key, delay)
    if not (IsInGroup and IsInGroup()) then return end
    pending[key] = true
    if not flushTicker and C_Timer and C_Timer.NewTicker then flushTicker = C_Timer.NewTicker(2, flush) end
    if C_Timer and C_Timer.After then C_Timer.After(delay or 0.5, flush) else flush() end
end

-- A cast of my own goes out at once. One I only watched goes out after a short random wait, unless somebody else reports that
-- druid first, so a raid full of YRT does not answer the same cast twenty times.
function B.ShareSeen(key, unit)
    if not (IsInGroup and IsInGroup()) then return end
    if unit == "player" or key == myKey() then B.Share(key, 0.3) return end
    local stamp = now()
    local wait = 2 + (math.random and math.random() * 2 or 0)
    if C_Timer and C_Timer.After then
        C_Timer.After(wait, function() if not heard[key] or heard[key] < stamp then B.Share(key, 0) end end)
    end
end

-- When the group changes, tell newcomers what I know (my own cooldown and the casts I have seen).
local syncQueued = false
function B.SyncSoon()
    if syncQueued or not (C_Timer and C_Timer.After) then return end
    syncQueued = true
    C_Timer.After(4 + (math.random and math.random() * 4 or 0), function()
        syncQueued = false
        if not (IsInGroup and IsInGroup()) then return end
        if now() - lastFull < 60 or now() - lastAnyHeard < 6 then return end   -- somebody just did it
        lastFull = now()
        local me = myKey()
        if not locked() and ns.SendPayload then ns.SendPayload("b", "?", "GROUP", nil, true) end   -- ask every druid for its own state
        for key in pairs(used) do B.Share(key, 0.2) end
        local class = UnitClass and select(2, UnitClass("player"))
        if me and class == "DRUID" and selfLeft(20484) then B.Share(me, 0.2) end
    end)
end

ns.OnPayload.b = function(sender, channel, payload)
    local tier = ns.SenderTier and ns.SenderTier(sender, channel)
    if tier ~= "leader" and tier ~= "group" then return end
    if payload == "?" then
        -- somebody joined or reloaded and asks for the state: a druid answers for itself after a short random wait
        local class = UnitClass and select(2, UnitClass("player"))
        local me = myKey()
        if class == "DRUID" and me and C_Timer and C_Timer.After then
            C_Timer.After(1 + (math.random and math.random() * 2 or 0), function() B.Share(me, 0) end)
        end
        return
    end
    local inGroup, me, t, changed = {}, myKey(), now(), false
    local cd = SPELLS[20484].cd
    local from = string.lower(ns.BaseName and ns.BaseName(sender) or sender or "")
    for _, c in ipairs(ns.ReadGroup()) do inGroup[c.name] = true end
    for entry in string.gmatch(payload or "", "[^;]+") do
        local key, age, flag = string.match(entry, "^(.-),(%d+),?(%d*)$")
        age = tonumber(age)
        if key and age and inGroup[key] and key ~= me then
            heard[key] = t
            if flag == "1" and (key == from or string.sub(key, 1, #from + 1) == from .. " " or string.sub(from, 1, #key + 1) == key .. " ") then
                -- the druid's own client: this is the real state, newer or older, ready or not
                if age >= cd then
                    if used[key] then used[key] = nil changed = true end
                else
                    local stamp = t - age
                    if not used[key] or math.abs(used[key] - stamp) > 3 then used[key] = stamp changed = true end
                end
            elseif age < cd then
                local stamp = t - age
                if not used[key] or stamp > used[key] + 8 then used[key] = stamp changed = true end
            end
        end
    end
    lastAnyHeard = t
    if changed then
        if B.Persist then B.Persist() end
        B.Repaint()
    end
end

-- Keep what is known across a /reload (stored as real-world time, dropped once the 30 minutes are over).
local function epoch() return (GetServerTime and GetServerTime()) or (time and time()) or 0 end
function B.Persist()
    if not ns.db then return end
    local out, t, e = {}, now(), epoch()
    for k, v in pairs(used) do
        local age = t - v
        if age >= 0 and age < SPELLS[20484].cd then out[k] = e - age end
    end
    ns.db.brezUsed = out
end
local restored = false
local function restore()
    if restored or not ns.db then return end
    restored = true
    local t, e = now(), epoch()
    for k, ep in pairs(ns.db.brezUsed or {}) do
        local age = type(ep) == "number" and (e - ep)
        if age and age >= 0 and age < SPELLS[20484].cd and not used[k] then used[k] = t - age end
    end
end

-- After a fight the game lets addon messages through again: my own druid says where its Rebirth stands, ready or not, and
-- the casts I held back go out. Nothing is cleared at the end of a fight, the 30 minutes keep running from boss to boss.
local lastAfter = 0
function B.AfterCombat()
    if now() - lastAfter < 15 then return end
    lastAfter = now()
    if not (C_Timer and C_Timer.After) then return end
    C_Timer.After(2 + (math.random and math.random() * 2 or 0), function()
        if not (IsInGroup and IsInGroup()) then return end
        local class = UnitClass and select(2, UnitClass("player"))
        local me = myKey()
        if class == "DRUID" and me then B.Share(me, 0.2) end
    end)
end

-- My own druid is watched by its cooldown, not by the cast event (the game can hide the spell id of a cast made in combat):
-- every second the real cooldown is read, and whenever it started, ended or moved, the new state goes out at once. The state
-- is also repeated every two minutes, so a report lost to a blocked message or a reload is made up for.
local pollSig, lastBeat = nil, 0
local pollTicker
local function pollSelf()
    if not (IsInGroup and IsInGroup()) then pollSig = nil return end
    local class = UnitClass and select(2, UnitClass("player"))
    if class ~= "DRUID" then return end
    local me = myKey()
    if not me then return end
    local left = selfLeft(20484)
    if left == nil then return end                                  -- unreadable right now (global cooldown, hidden value)
    local cd = SPELLS[20484].cd
    local t = now()
    local sig
    if left > 0 then sig = "c" .. math.floor((t + left) / 3) else sig = "r" end
    local changed = sig ~= pollSig
    pollSig = sig
    if left > 0 then
        local stamp = t - (cd - left)
        if not used[me] or math.abs(used[me] - stamp) > 3 then used[me] = stamp if B.Persist then B.Persist() end B.Repaint() end
    elseif used[me] then
        used[me] = nil
        if B.Persist then B.Persist() end
        B.Repaint()
    end
    if changed or t - lastBeat >= 120 then
        lastBeat = t
        B.Share(me, 0)
    end
end
B.PollSelf = pollSelf
local function startPoll()
    if pollTicker or not (C_Timer and C_Timer.NewTicker) then return end
    pollTicker = C_Timer.NewTicker(1, function() pcall(pollSelf) end)
end

-- Cast events from every raid member are only listened to while I am in a group.
local ev = CreateFrame("Frame")
local casting = false
local function castWatch()
startPoll()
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
    elseif event == "ENCOUNTER_END" or event == "PLAYER_REGEN_ENABLED" then B.AfterCombat()
    else restore() castWatch() B.Repaint() B.SyncSoon() end
end)
for _, e in ipairs({ "GROUP_ROSTER_UPDATE", "PLAYER_ENTERING_WORLD", "ENCOUNTER_END", "PLAYER_REGEN_ENABLED" }) do pcall(ev.RegisterEvent, ev, e) end
castWatch()
