-- PageAttune.lua: "Attunements" (guild leadership). Everyone in the guild whose addon reported, with the quest step they are on.
-- Hover the step to see the quest name, the step number and the quest's progress.
local addonName, ns = ...
local W = ns.W
local C = W.C
local PAGE_W, BODY_H = ns.PAGE_W, ns.BODY_H
local A = ns.Attunes

local at = { rows = {}, sel = "ony" }
ns.ui.attune = at
local ROW_H = 24
local COLS = { name = 0, level = 190, rank = 236, step = 372, status = 462, upd = 640 }

local function classHex(class)
    local cc = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    if not cc then return "|cffffffff" end
    return string.format("|cff%02x%02x%02x", math.floor(cc.r * 255 + 0.5), math.floor(cc.g * 255 + 0.5), math.floor(cc.b * 255 + 0.5))
end

local function age(t)
    local d = (time and time() or 0) - (t or 0)
    if d < 90 then return "now" end
    if d < 5400 then return math.floor(d / 60 + 0.5) .. "m ago" end
    if d < 129600 then return math.floor(d / 3600 + 0.5) .. "h ago" end
    return math.floor(d / 86400 + 0.5) .. "d ago"
end

local STATE_TEXT = { D = "Attuned", L = "In quest log", P = "Next quest not picked up", N = "Not started" }
local STATE_COLOR = { D = "|cff4cd964", L = "|cffffffff", P = "|cffffd24a", N = "|cff8c919c" }

local function showTip(self)
    local e = self.entry
    if not e or not GameTooltip then return end
    local rec = e.rec
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    local who = e.name .. (e.e.fac and (" - " .. e.e.fac .. " chain") or "")
    GameTooltip:AddLine(who, 1, 1, 1)
    if rec.state == "D" then
        GameTooltip:AddLine("Attuned: " .. (rec.q ~= "" and rec.q or "chain finished"), 0.3, 0.85, 0.4)
    else
        GameTooltip:AddLine(rec.q ~= "" and rec.q or "?", 1, 0.82, 0.2)
        GameTooltip:AddLine(string.format("Step %d/%d", rec.step, rec.total), 1, 1, 1)
        if rec.d ~= "" then GameTooltip:AddLine(rec.d, 0.8, 0.8, 0.8, true) end
        GameTooltip:AddLine(STATE_TEXT[rec.state] or "", 0.55, 0.57, 0.61)
    end
    GameTooltip:AddLine("Reported " .. age(e.e.t), 0.55, 0.57, 0.61)
    GameTooltip:Show()
end

local function makeRow(i)
    local r = CreateFrame("Frame", nil, at.list.content)
    r:SetSize(PAGE_W - 12, ROW_H)
    r:SetPoint("TOPLEFT", 0, -(i - 1) * ROW_H)
    r.name = W.Text(r, 11, C.text)
    r.name:SetPoint("LEFT", COLS.name + 4, 0)
    r.name:SetWidth(180)
    r.level = W.Text(r, 11, C.text)
    r.level:SetPoint("LEFT", COLS.level, 0)
    r.rank = W.Text(r, 11, C.text)
    r.rank:SetPoint("LEFT", COLS.rank, 0)
    r.rank:SetWidth(130)
    r.stepHit = CreateFrame("Frame", nil, r)
    r.stepHit:SetSize(84, ROW_H)
    r.stepHit:SetPoint("LEFT", COLS.step - 4, 0)
    r.stepHit:EnableMouse(true)
    r.stepHit:SetScript("OnEnter", showTip)
    r.stepHit:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    r.step = W.Text(r.stepHit, 12, C.text)
    r.step:SetPoint("LEFT", 4, 0)
    r.status = W.Text(r, 11, C.text)
    r.status:SetPoint("LEFT", COLS.status, 0)
    r.status:SetWidth(170)
    r.upd = W.Text(r, 10, C.dim)
    r.upd:SetPoint("LEFT", COLS.upd, 0)
    return r
end

local function build(page)
    at.refresh = W.Button(page, "Refresh roster", 120, function()
        if ns.Specs then ns.Specs.RefreshRoster() end
        ns.RefreshAttune()
    end, true)
    at.refresh:SetPoint("TOPLEFT", 0, 0)
    at.ask = W.Button(page, "Ask guild", 100, function()
        if A.AskGuild() then at.status:SetText("Asked the guild. Reports arrive over the next few seconds.") end
    end)
    at.ask:SetPoint("LEFT", at.refresh, "RIGHT", 8, 0)
    at.pick = W.Dropdown(page, 190, function() local d = A.Def(at.sel) return d and d.name or "Attunement" end, function()
        local items = {}
        for _, d in ipairs(A.DEFS) do items[#items + 1] = { key = d.key, label = d.name } end
        return { items = items, onPick = function(it) at.sel = it.key ns.RefreshAttune() end }
    end)
    at.pick:SetPoint("LEFT", at.ask, "RIGHT", 8, 0)
    at.online = W.Button(page, "Online only: off", 130, function()
        at.onlineOnly = not at.onlineOnly
        at.online.text:SetText(at.onlineOnly and "Online only: on" or "Online only: off")
        ns.RefreshAttune()
    end)
    at.online:SetPoint("LEFT", at.pick, "RIGHT", 8, 0)
    at.status = W.Text(page, 11, C.dim)
    at.status:SetPoint("TOPLEFT", 0, -40)
    at.status:SetWidth(PAGE_W)

    -- leaders: send everyone who is not attuned a banner (every addon checks for itself)
    at.noteLbl = W.Text(page, 12, C.text)
    at.noteLbl:SetPoint("TOPLEFT", 0, -66)
    at.noteLbl:SetText("Reminder note")
    at.note = W.Input(page, 320)
    at.note:SetPoint("LEFT", at.noteLbl, "RIGHT", 12, 0)
    at.note.edit:SetMaxLetters(100)
    at.remind = W.Button(page, "Remind slackers", 150, function()
        local ok, n = A.Remind(at.sel, at.note.edit:GetText())
        if ok then at.status:SetText(string.format("Reminder sent to the guild. %d reporting member(s) are not attuned; they see a banner out of combat.", n or 0)) end
    end, true)
    at.remind:SetPoint("LEFT", at.note, "RIGHT", 10, 0)
    at.remindMe = W.Button(page, "Remind me", 110, function() A.RemindMe(at.sel, at.note.edit:GetText()) end)
    at.remindMe:SetPoint("LEFT", at.remind, "RIGHT", 8, 0)

    local labels = { name = "CHARACTER", level = "LEVEL", rank = "RANK", step = "STEP (hover)", status = "STATUS", upd = "REPORTED" }
    for key, x in pairs(COLS) do
        local h = W.Text(page, 10, C.dim)
        h:SetPoint("TOPLEFT", x + 4, -104)
        h:SetText(labels[key])
    end
    at.list = W.ScrollArea(page, PAGE_W, BODY_H - 126)
    at.list:SetPoint("TOPLEFT", 0, -120)
    at.empty = W.Text(page, 12, C.dim)
    at.empty:SetPoint("TOPLEFT", 4, -132)
    at.empty:SetWidth(PAGE_W - 20)
end

function ns.RefreshAttune()
    if not at.refresh then return end
    if ns.Specs and #ns.Specs.roster == 0 then ns.Specs.ReadRoster() end
    local leader = A.CanLead()
    at.noteLbl:SetShown(leader and true or false) at.note:SetShown(leader and true or false) at.remind:SetShown(leader and true or false) at.remindMe:SetShown(leader and true or false)
    local rows = leader and A.Rows(at.sel, at.onlineOnly) or {}
    for i = 1, #rows do
        local r = at.rows[i]
        if not r then r = makeRow(i) at.rows[i] = r end
        local e = rows[i]
        r.stepHit.entry = e
        r:Show()
        local m = e.m
        r.name:SetText(classHex(m and m.class) .. e.name .. "|r" .. ((m and not m.online) and " |cff8c919c(off)|r" or ""))
        r.level:SetText(m and tostring(m.level) or "")
        r.rank:SetText(m and m.rank or "")
        local rec = e.rec
        local col = STATE_COLOR[rec.state] or "|cffffffff"
        r.step:SetText(rec.state == "N" and "|cff8c919c-|r" or (col .. rec.step .. "/" .. rec.total .. "|r"))
        r.status:SetText(col .. (STATE_TEXT[rec.state] or "") .. "|r")
        r.upd:SetText(age(e.e.t))
    end
    for i = #rows + 1, #at.rows do at.rows[i]:Hide() end
    at.list:SetContentHeight(math.max(#rows * ROW_H, 10))
    if not leader then
        at.empty:SetText("This page is for guild ranks 0 and 1. Members of ranks 0 to 3, level 55 and up, report their attunement progress to it automatically.")
        at.status:SetText("")
    elseif #rows == 0 then
        at.empty:SetText("Nobody in ranks 0 to 3 (level 55+) has reported yet. Press Ask guild, or wait: their addons report in the background.")
        at.status:SetText("")
    else
        at.empty:SetText("")
        local done, doing, none = A.Counts(rows)
        local d = A.Def(at.sel)
        at.status:SetText(string.format("%s: %d attuned, %d in progress, %d not started (%d reporting).", d and d.name or "", done, doing, none, #rows))
    end
end

ns.RegisterPage({ key = "attune", label = "Attunements", title = "Attunements", sub = "Quest step of guild ranks 0 to 3, level 55 and up (addon users). Hover a step to see the quest they are on.", order = 86,
    build = build, refresh = function() ns.RefreshAttune() end })
