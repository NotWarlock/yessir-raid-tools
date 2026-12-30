-- LootMasterUI.lua: the windows of the Loot Master addon (sideloaded into Yessir Raid Tools).
--   Response window: every raider. Item rows with buttons, a note box and a timer.
--   Leader window:   the loot master and the council. Council voting table, or the roll tracker with the roll-off.
--   Offer popup:     when a corpse is opened as master looter: "send these items to the raid".
local addonName, ns = ...
local W = ns.W
local C = W.C
local M = ns.LM

local UI = {}
ns.LMUI = UI

local R_ROW = 132           -- height of one item row (with its note box) in the response window
local L_ROW = 28            -- height of one candidate row in the leader window
local ICON_FALLBACK = "Interface\\Icons\\INV_Misc_QuestionMark"

local function now() return (GetTime and GetTime()) or 0 end

local function classHex(class)
    local cc = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    if not cc then return "|cffffffff" end
    return string.format("|cff%02x%02x%02x", math.floor(cc.r * 255 + 0.5), math.floor(cc.g * 255 + 0.5), math.floor(cc.b * 255 + 0.5))
end

local function iconOf(link)
    local id = tonumber(string.match(tostring(link or ""), "item:(%d+)"))
    if id then
        local f = (C_Item and C_Item.GetItemIconByID) or GetItemIcon
        if f then
            local ok, tex = pcall(f, id)
            if ok and tex then return tex end
        end
    end
    return ICON_FALLBACK
end

local function tip(frame, link)
    frame:EnableMouse(true)
    frame:SetScript("OnEnter", function(self)
        if not GameTooltip or not self.link then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        pcall(GameTooltip.SetHyperlink, GameTooltip, self.link)
        GameTooltip:Show()
    end)
    frame:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
end

-- Windows overlap cleanly only when each sits in its own frame strata: inside one strata the parts of two windows
-- (their buttons, rows and text) interleave. The window in front gets FULLSCREEN, the others DIALOG.
local windows = {}
local function front(f)
    for _, w in ipairs(windows) do w:SetFrameStrata("DIALOG") end
    f:SetFrameStrata("FULLSCREEN")
end
UI.Front = front

local function movable(f)
    windows[#windows + 1] = f
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnMouseDown", function(self) front(self) end)      -- the window you click is the one on top
    f:SetScript("OnDragStart", function(self) self:StartMoving() self.moved = true end)
    f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
    f:SetClampedToScreen(true)
end

local function stateText(item)
    if item.state == "awarded" then return "|cff4cd964Awarded to " .. tostring(item.winner or "?") .. "|r" .. ((item.how and item.how ~= "") and (" |cff8c919c(" .. item.how .. ")|r") or "") end
    if item.state == "gone" then return "|cff8c919cRemoved by the loot master|r" end
    if item.state == "queued" then return "|cffffd24aWaiting for the loot master to start the roll|r" end
    if item.state == "rolled" then return "|cff8c919cRolls closed|r" end
    return ""
end

local function timeLeft(s)
    if not s then return 0 end
    return math.max(0, math.floor(s.endsAt - now() + 0.5))
end

-- ------------------------------------------------------------------ response window (raiders)
local rp = { rows = {} }

-- The window is only up while there is something to answer: council = the timer is running and an item is open;
-- rolls = only while an item is actually rolling with time left; it stays hidden until the loot master starts a roll.
local function windowActive(s)
    local left = timeLeft(s)
    for _, it in pairs(s.items) do
        -- an item I cannot use does not open the window (it is still there under "show items you can't use")
        if s.mode == "council" then
            if it.state == "open" and left > 0 and M.CanUse(it, s) then return true end
        else
            if it.state == "rolling" and left > 0 and M.CanUse(it, s) then return true end
        end
    end
    return false
end

local function itemOpen(s, item)
    local left = timeLeft(s)
    return (s.mode == "council" and item.state == "open" and left > 0) or (s.mode == "rolls" and item.state == "rolling" and left > 0)
end

local function buildResponse()
    local f = W.Box(UIParent, C.bg, C.border)
    f:SetSize(540, 200)
    f:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -50, -110)
    f:SetFrameStrata("DIALOG")
    movable(f)
    f:Hide()
    local bar = W.Rect(f, "ARTWORK", C.side)
    bar:SetPoint("TOPLEFT", 1, -1)
    bar:SetPoint("TOPRIGHT", -1, -1)
    bar:SetHeight(30)
    f.title = W.Text(f, 13, C.text)
    f.title:SetPoint("TOPLEFT", 12, -9)
    f.timer = W.Text(f, 13, C.warn)
    f.timer:SetPoint("TOPRIGHT", -12, -9)
    f.close = W.Button(f, "Close", 80, function()
        rp.closed = true
        f:Hide()
    end)
    f.toggle = W.Button(f, "", 170, function()
        rp.showAnswered = not rp.showAnswered
        UI.RefreshResponse()
    end)
    f.toggle2 = W.Button(f, "", 210, function()
        rp.showUnusable = not rp.showUnusable
        UI.RefreshResponse()
    end)
    f:SetScript("OnUpdate", function(self, elapsed)
        self.acc = (self.acc or 0) + (elapsed or 0)
        if self.acc < 0.25 then return end
        self.acc = 0
        local s = M.session
        if not (s and self:IsShown()) then return end
        local t = timeLeft(s)
        local waiting = false
        if s.mode == "rolls" then
            for _, it in pairs(s.items) do if it.state == "queued" then waiting = true end end
        end
        self.timer:SetText(t > 0 and (t .. "s") or (waiting and "waiting" or "time is up"))
        -- when the timer runs out (or the last open item is gone) redraw once: buttons go, the window closes by itself
        local active = windowActive(s)
        -- rolls: the window opens when the loot master starts a roll, so that is when the alert plays
        if active and not rp.wasActive and s.mode == "rolls" and not s.isLM and ns.PlaySound then pcall(ns.PlaySound, "alert") end
        rp.wasActive = active
        local sig = tostring(active) .. tostring(t > 0)
        if sig ~= self.sig then
            self.sig = sig
            UI.RefreshResponse()
        end
    end)
    rp.frame = f
end

local function makeResponseRow(i)
    local f = rp.frame
    local r = CreateFrame("Frame", nil, f)
    r:SetSize(516, R_ROW - 6)
    r:SetPoint("TOPLEFT", 12, -38 - (i - 1) * R_ROW)
    r.bg = W.Rect(r, "BACKGROUND", C.card)
    r.bg:SetAllPoints()
    r.iconFrame = CreateFrame("Frame", nil, r)
    r.iconFrame:SetSize(38, 38)
    r.iconFrame:SetPoint("TOPLEFT", 8, -8)
    r.icon = r.iconFrame:CreateTexture(nil, "ARTWORK")
    r.icon:SetAllPoints()
    tip(r.iconFrame)
    r.name = W.Text(r, 13, C.text)
    r.name:SetPoint("TOPLEFT", 56, -8)
    r.name:SetWidth(270)
    -- what I already have in that slot (set piece worn or in a bag, or the same token in a bag)
    r.have = W.Text(r, 11, C.text)
    r.have:SetPoint("TOPRIGHT", -10, -9)
    r.have:SetWidth(210)
    r.have:SetJustifyH("RIGHT")
    r.wear = W.Text(r, 11, C.dim)
    r.wear:SetPoint("TOPLEFT", 56, -28)
    r.wear:SetWidth(440)
    r.status = W.Text(r, 12, C.text)
    r.status:SetWidth(496)
    r.buttons = {}
    for k = 1, 5 do
        local b = W.Button(r, "", 96, function()
            local code = r.buttons[k].code
            if code then M.Respond(r.idx, code, r.note.edit:GetText()) end
        end)
        b:SetPoint("TOPLEFT", 8 + (k - 1) * 100, -52)
        r.buttons[k] = b
    end
    -- every item has its own note
    r.noteLbl = W.Text(r, 11, C.dim)
    r.noteLbl:SetPoint("TOPLEFT", 10, -90)
    r.noteLbl:SetText("Note:")
    r.note = W.Input(r, 454)
    r.note:SetPoint("TOPLEFT", 50, -84)
    r.note.edit:SetMaxLetters(100)
    r.note.edit:SetScript("OnEnterPressed", function(self)
        local m = M.session and M.session.mine[r.idx]
        if m then
            M.Respond(r.idx, m.resp, self:GetText())
        else
            ns.Print("Pick an answer for this item first, then press Enter to update the note.")
        end
        self:ClearFocus()
    end)
    rp.rows[i] = r
    return r
end

function UI.RefreshResponse()
    local s = M.session
    if not rp.frame then buildResponse() end
    local f = rp.frame
    if not s then f:Hide() return end
    if not windowActive(s) and not rp.forced then rp.wasActive = false f:Hide() return end
    if rp.closed and not rp.forced then f:Hide() return end
    f.title:SetText(string.format("YCLC: %s  |cff8c919c%s|r", s.boss ~= "" and s.boss or "Drops", M.ModeLabel(s.mode)))
    local list = {}
    local answered, hidden = 0, 0
    for idx, item in pairs(s.items) do
        -- an item I have already answered leaves the list while it is still open (the button under the list brings it back)
        if s.mode == "rolls" and not itemOpen(s, item) then
            -- rolls: raiders only see the item being rolled for right now, not queued or finished ones
        elseif itemOpen(s, item) and not M.CanUse(item, s) and not rp.showUnusable then hidden = hidden + 1
        elseif s.mine[item.idx] ~= nil and itemOpen(s, item) and not rp.showAnswered then answered = answered + 1
        else list[#list + 1] = item end
    end
    table.sort(list, function(a, b) return a.idx < b.idx end)
    local codes = (s.mode == "council") and M.COUNCIL_BUTTONS or M.ROLL_BUTTONS
    local council = s.mode == "council"
    for i, item in ipairs(list) do
        local r = rp.rows[i] or makeResponseRow(i)
        r.idx = item.idx
        if r.sid ~= s.id then r.sid = s.id r.note.edit:SetText("") end
        r:Show()
        r.iconFrame.link = item.link
        r.icon:SetTexture(iconOf(item.link))
        r.name:SetText(item.link)
        local eq, lvl = M.MyEquipped(item.link)
        local gain = M.ItemLevel(item.link) - lvl
        if #eq > 0 then
            local parts = {}
            for _, l in ipairs(eq) do parts[#parts + 1] = l end
            r.wear:SetText("You wear " .. table.concat(parts, " and ") .. (M.ItemLevel(item.link) > 0 and (string.format("  (%+d item levels)", gain)) or ""))
        else
            r.wear:SetText("Nothing in that slot, or it is not gear for a slot.")
        end
        local tierN, bidN, haveList = M.TierCount(item.link, s, item.idx)
        r.have:SetText("")
        if tierN and not M.TierUsable(item.link) then
            tierN = nil
            r.have:SetText("|cffe0645cNot for your class|r")
        end
        if tierN and haveList and haveList[1] then
            local h = haveList[1]
            for _, x in ipairs(haveList) do if x.where == "worn" then h = x break end end
            r.have:SetText("|cffffa040You have|r " .. h.link .. (h.where == "worn" and " |cffffa040(worn)|r" or " |cffffa040(in bag)|r"))
        end
        if tierN then
            r.wear:SetText(r.wear:GetText() .. "  |cff4cd964This gives you " .. tierN .. " piece(s) of the set (" .. tierN .. "P)"
                .. ((bidN or 0) > 0 and (", counting " .. bidN .. " you bid on") or "") .. ".|r")
        end
        local mine = s.mine[item.idx]
        local open = itemOpen(s, item)
        for k = 1, 5 do
            local b = r.buttons[k]
            local code = codes[k]
            if code and open then
                local label = M.RESP[code].label
                if s.mode == "rolls" and code == "M" then label = "Main spec (roll)" elseif s.mode == "rolls" and code == "O" then label = "Off spec (99)" end
                b.code = code
                b.text:SetText(label)
                b:SetActive(mine ~= nil and mine.resp == code)
                b:Show()
            else
                b.code = nil
                b:Hide()
            end
        end
        local showNote = council and open
        r.note:SetShown(showNote)
        r.noteLbl:SetShown(showNote)
        r.status:ClearAllPoints()
        r.bg:SetHeight(showNote and (R_ROW - 6) or 84)
        r:SetHeight(showNote and (R_ROW - 6) or 84)
        if open then
            if showNote then
                r.status:SetPoint("TOPLEFT", 12, -113)
                r.status:SetText(mine and ("|cff4cd964You answered: " .. M.RESP[mine.resp].label .. "|r  |cff8c919c(change it until the time is up; Enter updates the note)|r")
                    or "|cff8c919cYour note is sent with the answer you pick.|r")
            else
                r.status:SetPoint("TOPLEFT", 12, -84)
                r.status:SetText(mine and ("|cff4cd964You chose: " .. M.RESP[mine.resp].label .. "|r") or "")
            end
        else
            r.status:SetPoint("TOPLEFT", 10, -54)
            if mine and item.state ~= "awarded" and item.state ~= "gone" then
                r.status:SetText("|cff8c919cTime is up. Your answer: " .. M.RESP[mine.resp].label .. "|r")
            elseif item.state == "open" or item.state == "rolling" then
                r.status:SetText("|cff8c919cTime is up. You did not answer.|r")
            else
                r.status:SetText(stateText(item))
            end
        end
    end
    for i = #list + 1, #rp.rows do rp.rows[i]:Hide() end
    -- stack the rows: each is as tall as it needs
    local y = 38
    for i = 1, #list do
        local r = rp.rows[i]
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", 12, -y)
        y = y + r:GetHeight() + 6
    end
    local nAnswered = answered
    if rp.showAnswered then
        nAnswered = 0
        for _, item in pairs(s.items) do if s.mine[item.idx] ~= nil and itemOpen(s, item) then nAnswered = nAnswered + 1 end end
    end
    if #list == 0 and answered > 0 then
        if not rp.allDone then rp.allDone = W.Text(f, 12, C.dim) end
        rp.allDone:ClearAllPoints()
        rp.allDone:SetPoint("TOPLEFT", 14, -(y + 2))
        rp.allDone:SetText("You have answered every item.")
        rp.allDone:Show()
        y = y + 22
    elseif rp.allDone then rp.allDone:Hide() end
    f.toggle:ClearAllPoints()
    f.toggle:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -(y + 6))
    f.toggle:SetShown(nAnswered > 0)
    f.toggle.text:SetText(rp.showAnswered and "Hide answered items" or ("Show answered items (" .. answered .. ")"))
    local unusableN = hidden
    if rp.showUnusable then
        unusableN = 0
        for _, item in pairs(s.items) do if itemOpen(s, item) and not M.CanUse(item, s) then unusableN = unusableN + 1 end end
    end
    f.toggle2:ClearAllPoints()
    f.toggle2:SetPoint("TOPLEFT", f, "TOPLEFT", nAnswered > 0 and 190 or 12, -(y + 6))
    f.toggle2:SetShown(unusableN > 0)
    f.toggle2.text:SetText(rp.showUnusable and "Hide items you can't use" or ("Show items you can't use (" .. hidden .. ")"))
    f:SetHeight(y + 40)
    f.close:ClearAllPoints()
    f.close:SetPoint("TOPRIGHT", f, "TOPLEFT", 528, -(y + 6))
    -- arrange the windows only when this one appears or changes height, never on every refresh
    local fresh = (not f:IsShown()) or rp.laidH ~= y
    rp.laidH = y
    f:Show()
    if fresh then UI.Layout() front(f) end
end

-- ------------------------------------------------------------------ leader window (loot master and council)
local ld = { rows = {}, itemRows = {}, picks = {}, sel = 1 }

-- Keep the answer window (right) and the council window (left) from covering each other: shrink both to fit
-- side by side. A window you dragged yourself stays where you put it until the next session.
local function pxRect(f)
    local l, r = f:GetLeft(), f:GetRight()
    local sc = f:GetEffectiveScale()
    if type(l) ~= "number" or type(r) ~= "number" or type(sc) ~= "number" then return nil end
    return l * sc, r * sc
end

function UI.Layout(again)
    local w = UIParent:GetRight() or UIParent:GetWidth() or 1024
    local h = UIParent:GetTop() or UIParent:GetHeight() or 768
    local resp, led = rp.frame, ld.frame
    -- a window you dragged is never moved or resized again until the next session
    local respAuto = resp and resp:IsShown() and not resp.moved
    local ledAuto = led and led:IsShown() and not led.moved
    local sr = respAuto and 1 or (resp and resp:GetScale()) or 1
    if respAuto then
        sr = math.max(0.5, math.min(1, (h - 130) / math.max(1, resp:GetHeight()), (w * 0.45) / 540))
        resp:SetScale(sr)
        resp:ClearAllPoints()
        resp:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -20, -80)
    end
    local sl = 1
    if ledAuto then
        local used = respAuto and (540 * sr + 20) or 0
        sl = math.max(0.5, math.min(1, (w - 40 - used - 20) / 820, (h - 130) / 540))
        led:SetScale(sl)
        led:ClearAllPoints()
        led:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 20, -80)
    end
    -- both placed by me: check what is really on screen and shrink the council window until they no longer touch
    if respAuto and ledAuto then
        for _ = 1, 4 do
            local ll, lr = pxRect(led)
            local rl = pxRect(resp)
            if not (ll and lr and rl) or lr <= rl - 8 then break end
            local want = (rl - 8 - ll) / (lr - ll)
            if want <= 0 then break end
            sl = math.max(0.4, sl * want)
            led:SetScale(sl)
        end
        -- edges can settle a moment after anchoring: check once more
        if not again and C_Timer and C_Timer.After then C_Timer.After(0.1, function() UI.Layout(true) end) end
    end
end

function UI.LayoutInfo()
    local function line(n, f)
        if not f then return n .. ": not built" end
        local l, r = f:GetLeft(), f:GetRight()
        return string.format("%s: shown=%s scale=%.2f left=%s right=%s moved=%s", n, tostring(f:IsShown()), f:GetScale(), tostring(l and math.floor(l)), tostring(r and math.floor(r)), tostring(f.moved))
    end
    ns.Print(string.format("screen %s x %s (UIParent scale %.2f)", tostring(UIParent:GetWidth()), tostring(UIParent:GetHeight()), UIParent:GetEffectiveScale()))
    ns.Print(line("answer window", rp.frame))
    ns.Print(line("council window", ld.frame))
end

local function check(parent)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(18, 18)
    b.box = W.Box(b, C.input, C.border)
    b.box:SetAllPoints()
    b.fill = W.Rect(b.box, "OVERLAY", { 0.96, 0.78, 0.45, 1 })
    b.fill:SetPoint("TOPLEFT", 4, -4)
    b.fill:SetPoint("BOTTOMRIGHT", -4, 4)
    function b:SetOn(v) self.fill:SetShown(v and true or false) end
    b:SetOn(false)
    return b
end

local function buildLeader()
    local f = W.Box(UIParent, C.bg, C.border)
    f:SetSize(820, 540)
    f:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 50, -110)
    f:SetFrameStrata("DIALOG")
    movable(f)
    f:Hide()
    local bar = W.Rect(f, "ARTWORK", C.side)
    bar:SetPoint("TOPLEFT", 1, -1)
    bar:SetPoint("TOPRIGHT", -1, -1)
    bar:SetHeight(30)
    f.title = W.Text(f, 13, C.text)
    f.title:SetPoint("TOPLEFT", 12, -9)
    f.timer = W.Text(f, 13, C.warn)
    f.timer:SetPoint("TOPRIGHT", -80, -9)
    f.closeBtn = W.Button(f, "Hide", 60, function() f:Hide() end)
    f.closeBtn:SetPoint("TOPRIGHT", -6, -3)
    f.closeBtn:SetHeight(22)

    -- left: the items
    f.itemBox = W.ScrollArea(f, 222, 370)             -- scrolls when there are more items than fit
    f.itemBox:SetPoint("TOPLEFT", 10, -40)
    -- right: header of the chosen item
    f.iconFrame = CreateFrame("Frame", nil, f)
    f.iconFrame:SetSize(40, 40)
    f.iconFrame:SetPoint("TOPLEFT", 232, -40)
    f.icon = f.iconFrame:CreateTexture(nil, "ARTWORK")
    f.icon:SetAllPoints()
    tip(f.iconFrame)
    f.itemName = W.Text(f, 14, C.text)
    f.itemName:SetPoint("TOPLEFT", 282, -42)
    f.itemName:SetWidth(520)
    f.itemState = W.Text(f, 11, C.dim)
    f.itemState:SetPoint("TOPLEFT", 282, -62)
    f.itemState:SetWidth(520)
    f.headers = {}
    f.list = W.ScrollArea(f, 580, 300)
    f.list:SetPoint("TOPLEFT", 232, -112)
    f.empty = W.Text(f, 12, C.dim)
    f.empty:SetPoint("TOPLEFT", 240, -124)
    f.empty:SetWidth(540)
    f.msg = W.Text(f, 11, C.dim)
    f.msg:SetPoint("BOTTOMLEFT", 12, 10)
    f.msg:SetWidth(790)

    -- action buttons (shown by mode)
    local function act(label, width, fn, primary) return W.Button(f, label, width, fn, primary) end
    local function selected()
        local s = M.session
        return s and s.items[ld.sel] and ld.sel or nil
    end
    local function picked()
        local out = {}
        for k in pairs(ld.picks) do out[#out + 1] = k end
        table.sort(out)
        return out
    end
    local function awardPicked()
        local idx, s = selected(), M.session
        if not idx then return end
        local p = picked()
        local key
        if #p == 1 then key = p[1] elseif s.pick[idx] then key = s.pick[idx] end
        if not key then ns.Print("Tick one raider to award the item to.") return end
        if M.AwardCandidate(idx, key) then ld.picks = {} end
    end
    f.bAward = act("Award ticked raider", 150, awardPicked, true)
    f.bDE = act("Disenchant", 90, function() local i = selected() if i then M.AwardDE(i) end end)
    f.bReopen = act("Re-open", 80, function() local i = selected() if i then M.Reopen(i) end end)
    f.bExtend = act("+30s", 60, function() M.Extend(30) end)
    f.bDrop = act("Remove item", 100, function() local i = selected() if i then M.Drop(i) end end)
    f.bStart = act("Start roll", 90, function() local i = selected() if i then ld.picks = {} M.StartRoll(i) end end, true)
    f.bStop = act("Stop rolls", 90, function() local i = selected() if i then M.StopRolls(i) end end)
    f.bRollOff = act("Roll off ticked", 120, function()
        local i = selected()
        if i then
            local p = picked()
            if M.RollOff(i, p) then ld.picks = {} end
        end
    end)
    f.bEnd = act("End session", 100, function() M.End() end)
    f.buttons = { f.bAward, f.bDE, f.bReopen, f.bExtend, f.bDrop, f.bStart, f.bStop, f.bRollOff, f.bEnd }
    f:SetScript("OnUpdate", function(self, elapsed)
        self.acc = (self.acc or 0) + (elapsed or 0)
        if self.acc < 0.25 then return end
        self.acc = 0
        local s = M.session
        if s and self:IsShown() then
            local t = timeLeft(s)
            self.timer:SetText(t > 0 and (t .. "s") or "time is up")
        end
    end)
    ld.frame = f
end

local function makeItemRow(i)
    local f = ld.frame
    local r = CreateFrame("Button", nil, f.itemBox.content)
    r:SetSize(210, 42)
    r:SetPoint("TOPLEFT", 0, -(i - 1) * 46)
    r.bg = W.Rect(r, "BACKGROUND", C.card)
    r.bg:SetAllPoints()
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(32, 32)
    r.icon:SetPoint("LEFT", 5, 0)
    r.text = W.Text(r, 11, C.text)
    r.text:SetPoint("LEFT", 44, 0)
    r.text:SetWidth(160)
    r:SetScript("OnClick", function() ld.sel = r.idx ld.picks = {} UI.RefreshLeader() end)
    ld.itemRows[i] = r
    return r
end

local COUNCIL_COLS = { name = 30, answer = 156, note = 246, tier = 330, ilvl = 396, won = 436, votes = 476, vote = 514 }
local ROLL_COLS = { name = 30, roll = 190, tier = 250, dupes = 340 }

local function makeCandRow(i)
    local f = ld.frame
    local r = CreateFrame("Frame", nil, f.list.content)
    r:SetSize(570, L_ROW)
    r:SetPoint("TOPLEFT", 0, -(i - 1) * L_ROW)
    r.bg = W.Rect(r, "BACKGROUND", { 0.14, 0.17, 0.2, 0.0 })
    r.bg:SetAllPoints()
    r.check = check(r)
    r.check:SetPoint("LEFT", 4, 0)
    r.check:SetScript("OnClick", function()
        if ld.picks[r.key] then ld.picks[r.key] = nil else ld.picks[r.key] = true end
        UI.RefreshLeader()
    end)
    r.name = W.Text(r, 12, C.text)
    r.name:SetPoint("LEFT", 30, 0)
    r.name:SetWidth(120)
    r.a = W.Text(r, 12, C.text)
    r.a:SetPoint("LEFT", COUNCIL_COLS.answer, 0)
    r.a:SetWidth(86)
    r.noteFs = W.Text(r, 11, C.dim)
    r.noteFs:SetPoint("LEFT", COUNCIL_COLS.note, 0)
    r.noteFs:SetWidth(146)
    r.tierFs = W.Text(r, 12, C.text)
    r.tierFs:SetPoint("LEFT", COUNCIL_COLS.tier, 0)
    r.ilvl = W.Text(r, 12, C.text)
    r.ilvl:SetPoint("LEFT", COUNCIL_COLS.ilvl, 0)
    r.won = W.Text(r, 12, C.dim)
    r.won:SetPoint("LEFT", COUNCIL_COLS.won, 0)
    r.votes = W.Text(r, 12, C.text)
    r.votes:SetPoint("LEFT", COUNCIL_COLS.votes, 0)
    r.voteBtn = W.Button(r, "Vote", 50, function() M.Vote(ld.sel, r.key) end)
    r.voteBtn:SetPoint("LEFT", COUNCIL_COLS.vote, 0)
    r.voteBtn:SetHeight(22)
    r.hit = CreateFrame("Frame", nil, r)
    r.hit:SetPoint("LEFT", COUNCIL_COLS.answer, 0)
    r.hit:SetSize(300, L_ROW)
    r.hit:EnableMouse(true)
    r.hit:SetScript("OnEnter", function(self)
        if not GameTooltip or not r.cand then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(r.cand.name, 1, 1, 1)
        if r.cand.note and r.cand.note ~= "" then GameTooltip:AddLine(r.cand.note, 1, 0.82, 0.2, true) end
        if r.cand.tier then
            local base = r.cand.tierBase
            if base and base ~= r.cand.tier then
                GameTooltip:AddLine("This piece alone: " .. base .. " piece(s) of the set", 0.3, 0.85, 0.4)
                GameTooltip:AddLine("With their other bids also awarded: " .. r.cand.tier .. " piece(s)", 1, 0.82, 0.2)
                for _, l in ipairs(M.TierOtherBids(ld.sel, r.key)) do GameTooltip:AddLine("  also bidding on " .. l, 0.8, 0.8, 0.8) end
            else
                GameTooltip:AddLine("Would have " .. r.cand.tier .. " piece(s) of this set with it", 0.3, 0.85, 0.4)
            end
        end
        for _, l in ipairs(r.cand.eq or {}) do GameTooltip:AddLine("Wears: " .. l, 0.8, 0.8, 0.8) end
        GameTooltip:AddLine("Won " .. r.cand.wins .. " item(s) in the last 28 days", 0.55, 0.57, 0.61)
        GameTooltip:Show()
    end)
    r.hit:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    ld.rows[i] = r
    return r
end

local function setHeaders(cols, labels)
    local f = ld.frame
    for _, h in ipairs(f.headers) do h:Hide() end
    local n = 0
    for key, x in pairs(cols) do
        n = n + 1
        local h = f.headers[n]
        if not h then h = W.Text(f, 10, C.dim) f.headers[n] = h end
        h:ClearAllPoints()
        h:SetPoint("TOPLEFT", 232 + x, -96)
        h:SetText(labels[key] or "")
        h:Show()
    end
end

function UI.RefreshLeader()
    local s = M.session
    if not ld.frame then buildLeader() end
    local f = ld.frame
    if not s or not (s.isLM or s.isCouncil) then f:Hide() return end
    f.title:SetText(string.format("%s: %s  |cff8c919c%s%s|r", s.isLM and "YCLC loot master" or "YCLC", s.boss ~= "" and s.boss or "Drops", M.ModeLabel(s.mode),
        s.solo and ", solo test" or (s.test and ", test awards" or "")))
    local list = {}
    for _, item in pairs(s.items) do list[#list + 1] = item end
    table.sort(list, function(a, b) return a.idx < b.idx end)
    if not s.items[ld.sel] then ld.sel = list[1] and list[1].idx or 1 end
    for i, item in ipairs(list) do
        local r = ld.itemRows[i] or makeItemRow(i)
        r.idx = item.idx
        r:Show()
        r.icon:SetTexture(iconOf(item.link))
        local mark = (item.state == "awarded") and "|cff4cd964done|r " or ""
        r.text:SetText(mark .. item.link)
        r.bg:SetColorTexture(item.idx == ld.sel and 0.2 or 0.11, item.idx == ld.sel and 0.17 or 0.09, item.idx == ld.sel and 0.14 or 0.07, 1)
    end
    for i = #list + 1, #ld.itemRows do ld.itemRows[i]:Hide() end
    f.itemBox:SetContentHeight(math.max(370, #list * 46))

    local item = s.items[ld.sel]
    if not item then local fresh = not f:IsShown() f:Show() if fresh then UI.Layout() front(f) end return end
    f.iconFrame.link = item.link
    f.icon:SetTexture(iconOf(item.link))
    f.itemName:SetText(item.link)
    local council = s.mode == "council"
    local rows = {}
    if council then
        rows = M.Candidates(item.idx)
        setHeaders(COUNCIL_COLS, { name = "RAIDER", answer = "ANSWER", note = "NOTE", tier = M.TierPiece(item.link) and "SET" or "", ilvl = "ILVL", won = "WON", votes = "VOTES", vote = "" })
        f.itemState:SetText(stateText(item) ~= "" and stateText(item) or string.format("%d answer(s). Tick a raider and press Award. Vote with the Vote button.", #rows))
    else
        rows = M.RankedRolls(item.idx)
        setHeaders(ROLL_COLS, { name = "RAIDER", roll = "ROLL", tier = "FOR", dupes = "NOTE" })
        local st = stateText(item)
        f.itemState:SetText(st ~= "" and st or (item.state == "rolling" and "Rolling now. Rolls appear as raiders roll." or "Press Start roll."))
    end
    local shown = 0
    for i, cand in ipairs(rows) do
        local r = ld.rows[i] or makeCandRow(i)
        r.key = cand.key
        r.cand = cand
        r:Show()
        shown = shown + 1
        r.check:SetOn(ld.picks[cand.key] == true)
        r.bg:SetColorTexture(0.2, 0.17, 0.14, ld.picks[cand.key] and 0.9 or (i % 2 == 0 and 0.35 or 0.0))
        r.name:SetText(classHex(cand.class) .. cand.name .. "|r")
        if council then
            r.a:SetText(M.RESP[cand.resp].label) r.a:Show()
            local isTier = M.TierPiece(item.link) ~= nil
            r.noteFs:SetWidth(isTier and 78 or 146)
            r.noteFs:SetText(cand.note or "") r.noteFs:Show()
            -- tier pieces: how many pieces of the set the raider would wear with this one
            -- "5P / 6P": this piece alone gives 5, with the raider's other bids on the set also awarded it is 6
            local tierTxt = ""
            if isTier and cand.tier then
                if cand.tierBase and cand.tierBase ~= cand.tier then
                    tierTxt = "|cff4cd964" .. cand.tierBase .. "P|r|cffffd24a / " .. cand.tier .. "P|r"
                else
                    tierTxt = "|cff4cd964" .. cand.tier .. "P|r"
                end
            end
            r.tierFs:SetText(tierTxt) r.tierFs:Show()
            local d = cand.ilvl or 0
            r.ilvl:SetText(d ~= 0 and string.format("%+d", d) or "0") r.ilvl:Show()
            r.won:SetText(tostring(cand.wins)) r.won:Show()
            r.votes:SetText(tostring(cand.votes)) r.votes:Show()
            r.voteBtn:Show()
            local myK = M.KeyOf(UnitName("player") or "")
            r.voteBtn:SetActive(myK ~= nil and s.votes[item.idx][myK] == cand.key)
            r.hit:Show()
        else
            r.a:SetText(tostring(cand.roll)) r.a:Show()
            r.noteFs:SetText(cand.tier == "M" and "Main spec" or "Off spec") r.noteFs:Show()
            r.ilvl:SetText(cand.dupes > 0 and ("rolled " .. (cand.dupes + 1) .. "x, first counts") or "") r.ilvl:Show()
            r.won:Hide() r.votes:Hide() r.voteBtn:Hide()
            r.tierFs:Hide()
            r.hit:Hide()
        end
    end
    -- in roll mode the columns sit differently: reuse the same widgets with their own x
    for i = 1, shown do
        local r = ld.rows[i]
        r.a:ClearAllPoints() r.noteFs:ClearAllPoints() r.ilvl:ClearAllPoints()
        if council then
            r.a:SetPoint("LEFT", COUNCIL_COLS.answer, 0) r.noteFs:SetPoint("LEFT", COUNCIL_COLS.note, 0) r.ilvl:SetPoint("LEFT", COUNCIL_COLS.ilvl, 0)
        else
            r.a:SetPoint("LEFT", ROLL_COLS.roll, 0) r.noteFs:SetPoint("LEFT", ROLL_COLS.tier, 0) r.ilvl:SetPoint("LEFT", ROLL_COLS.dupes, 0)
            r.ilvl:SetWidth(220)
        end
    end
    for i = shown + 1, #ld.rows do ld.rows[i]:Hide() end
    f.list:SetContentHeight(math.max(shown * L_ROW, 10))
    if shown == 0 then
        f.empty:SetText(council and "No answers yet." or "No rolls yet.")
    else
        f.empty:SetText("")
    end

    -- buttons: the loot master sees the award buttons, council members only vote
    local lm = s.isLM
    local isOpen = item.state ~= "awarded" and item.state ~= "gone"
    local x, y = 10, 440
    local function place(b, show)
        b:SetShown(show and true or false)
        if show then
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", x, -y)
            x = x + b:GetWidth() + 8
        end
    end
    place(f.bAward, lm and isOpen)
    place(f.bRollOff, lm and isOpen and not council)
    place(f.bStart, lm and isOpen and not council and item.state ~= "rolling")
    place(f.bStop, lm and not council and item.state == "rolling")
    place(f.bDE, lm and isOpen)
    place(f.bDrop, lm and isOpen)
    place(f.bExtend, lm)
    place(f.bReopen, lm and council and item.state == "open")      -- "Re-open" also restarts the timer
    place(f.bEnd, lm)
    f.bReopen.text:SetText("Restart timer")
    f.msg:SetText(lm and "Awards go through master loot when this corpse is open and you are the master looter; otherwise trade the item to the winner. Every award is saved in the history."
        or "You are on the loot council: vote with the Vote button. The loot master awards the item.")
    local fresh = not f:IsShown()
    f:Show()
    if fresh then UI.Layout() front(f) end
end

-- ------------------------------------------------------------------ offer popup (master looter opened a corpse)
local op = {}
local function buildOffer()
    local f = W.Box(UIParent, C.bg, C.border)
    f:SetSize(360, 78)
    f:SetPoint("TOP", UIParent, "TOP", 0, -140)
    f:SetFrameStrata("DIALOG")
    f:Hide()
    f.text = W.Text(f, 12, C.text)
    f.text:SetPoint("TOPLEFT", 12, -10)
    f.text:SetWidth(336)
    f.send = W.Button(f, "Send to raid", 120, function()
        f:Hide()
        M.Start(M.pending, {})
    end, true)
    f.send:SetPoint("BOTTOMLEFT", 12, 10)
    f.no = W.Button(f, "Not now", 80, function() f:Hide() end)
    f.no:SetPoint("LEFT", f.send, "RIGHT", 8, 0)
    op.frame = f
end

function UI.OfferLoot(items, where)
    if not M.Config().autoOffer then return end
    if M.session and M.session.isLM then return end
    if not op.frame then buildOffer() end
    if where == "bags" then
        op.frame.text:SetText("YCLC: " .. #items .. " item(s) from your bags are waiting to be handed out. Send them to the raid? You will trade them to the winners.")
    else
        op.frame.text:SetText("YCLC: " .. #items .. " item(s) worth handing out in this corpse. Send them to the raid?")
    end
    op.frame:Show()
end
function UI.HideOffer() if op.frame then op.frame:Hide() end end

-- ------------------------------------------------------------------ glue
function UI.Refresh()
    local s = M.session
    if not s then UI.HideAll() return end
    UI.RefreshResponse()
    UI.RefreshLeader()
end

function UI.OnSession()
    local s = M.session
    if not s then return end
    UI.HideOffer()
    rp.closed, rp.forced = false, false
    if rp.frame then rp.frame.moved = false end
    if ld.frame then ld.frame.moved = false end
    ld.sel, ld.picks = 1, {}
    UI.Refresh()
    rp.wasActive = false
    rp.showUnusable = false
    if not s.isLM and s.mode ~= "rolls" and ns.PlaySound then pcall(ns.PlaySound, "alert") end
end

function UI.OnEnd() rp.closed, rp.forced = false, false UI.HideAll() end

function UI.HideAll()
    if rp.frame then rp.frame:Hide() end
    if ld.frame then ld.frame:Hide() end
    UI.HideOffer()
end

function UI.ShowResponse()
    if M.session then rp.forced = true rp.closed = false UI.RefreshResponse() else ns.Print("No loot session is running.") end
end
-- the loot master started a roll, extended the time or re-opened an item: the window may come back
function UI.Reopen() rp.closed = false end
function UI.ShowLeader()
    if M.session and (M.session.isLM or M.session.isCouncil) then UI.RefreshLeader() else ns.Print("No loot session to show (or you are not on the council).") end
end
function UI.OpenLeader() UI.RefreshLeader() end
function UI.ResponseShown() return rp.frame ~= nil and rp.frame:IsShown() end

-- ------------------------------------------------------------------ hand-out window: who still has to be given what
local ow = { rows = {} }
local OW_ROW = 40
local OW_W, OW_LIST_H = 400, 240

local STATUS_TEXT = {
    ready = "|cff4cd964ready to trade|r",
    far = "|cfff2c94ctoo far|r",
    nobags = "|cffff6b6bnot in your bags|r",
    away = "|cffff6b6bnot in group|r",
}

local function groupClass(key)
    for _, c in ipairs(ns.ReadGroup and ns.ReadGroup() or {}) do
        if c.name == key then return c.class end
    end
end

local function buildOwed()
    local f = W.Box(UIParent, C.bg, C.border)
    f:SetSize(OW_W, 130 + OW_LIST_H)
    f:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -60, -420)
    f:SetFrameStrata("DIALOG")
    movable(f)
    f:Hide()
    local bar = W.Rect(f, "ARTWORK", C.side)
    bar:SetPoint("TOPLEFT", 1, -1)
    bar:SetPoint("TOPRIGHT", -1, -1)
    bar:SetHeight(30)
    f.title = W.Text(f, 13, C.text)
    f.title:SetPoint("TOPLEFT", 12, -9)
    f.title:SetText("YCLC: loot to hand out")
    f.hide = W.Button(f, "Hide", 60, function() f:Hide() end)
    f.hide:SetPoint("TOPRIGHT", -6, -3)
    f.hide:SetHeight(22)

    f.auto = check(f)
    f.auto:SetPoint("TOPLEFT", 12, -42)
    f.autoLbl = W.Text(f, 12, C.text)
    f.autoLbl:SetPoint("LEFT", f.auto, "RIGHT", 8, 0)
    f.autoLbl:SetText("Open trades automatically when the winner is close")
    f.auto:SetScript("OnClick", function()
        M.Config().autoTrade = not M.Config().autoTrade
        UI.RefreshOwed()
    end)
    f.next = W.Button(f, "Trade next in range", 160, function()
        for _, e in ipairs(M.Owed()) do
            if M.OwedStatus(e) == "ready" then M.TradeOwed(e.key) return end
        end
        ns.Print("YCLC: nobody on the list is close enough with the item in your bags.")
    end, true)
    f.next:SetPoint("TOPLEFT", 12, -70)
    f.clear = W.Button(f, "Clear list", 90, function() M.ClearOwed() end)
    f.clear:SetPoint("LEFT", f.next, "RIGHT", 8, 0)

    f.list = W.ScrollArea(f, OW_W - 24, OW_LIST_H)
    f.list:SetPoint("TOPLEFT", 12, -104)
    f.empty = W.Text(f, 12, C.dim)
    f.empty:SetPoint("TOPLEFT", 16, -112)
    f.empty:SetText("Nothing to hand out.")
    f:SetScript("OnUpdate", function(self, elapsed)
        self.acc = (self.acc or 0) + (elapsed or 0)
        if self.acc < 1 then return end
        self.acc = 0
        if self:IsShown() then UI.RefreshOwed() end        -- range and bags change while you move
    end)
    ow.frame = f
end

local function makeOwedRow(i)
    local r = CreateFrame("Frame", nil, ow.frame.list.content)
    r:SetSize(OW_W - 36, OW_ROW - 2)
    r:SetPoint("TOPLEFT", 0, -(i - 1) * OW_ROW)
    r.bg = W.Rect(r, "BACKGROUND", C.card)
    r.bg:SetAllPoints()
    r.iconFrame = CreateFrame("Frame", nil, r)
    r.iconFrame:SetSize(24, 24)
    r.iconFrame:SetPoint("LEFT", 4, 0)
    r.icon = r.iconFrame:CreateTexture(nil, "ARTWORK")
    r.icon:SetAllPoints()
    tip(r.iconFrame)
    r.name = W.Text(r, 12, C.text)                      -- the item
    r.name:SetPoint("TOPLEFT", 34, -4)
    r.name:SetWidth(OW_W - 150)
    if r.name.SetWordWrap then r.name:SetWordWrap(false) end
    r.status = W.Text(r, 11, C.dim)                     -- the winner and whether the trade can happen
    r.status:SetPoint("TOPLEFT", 34, -21)
    r.status:SetWidth(OW_W - 150)
    if r.status.SetWordWrap then r.status:SetWordWrap(false) end
    r.trade = W.Button(r, "Trade", 60, function() if r.key then M.TradeOwed(r.key) end end)
    r.trade:SetPoint("RIGHT", -26, 0)
    r.trade:SetHeight(22)
    r.x = W.Button(r, "X", 20, function() if r.id then M.RemoveOwed(r.id) end end)
    r.x:SetPoint("RIGHT", -3, 0)
    r.x:SetHeight(22)
    ow.rows[i] = r
    return r
end

function UI.RefreshOwed()
    if not ow.frame then return end
    local f = ow.frame
    local list = M.Owed()
    -- grouped by winner, so one trade can carry several items
    local sorted = {}
    for _, e in ipairs(list) do sorted[#sorted + 1] = e end
    table.sort(sorted, function(a, b) if a.key ~= b.key then return a.key < b.key end return (a.t or 0) < (b.t or 0) end)
    f.title:SetText("YCLC: loot to hand out (" .. #sorted .. ")")
    f.auto:SetOn(M.Config().autoTrade and true or false)
    f.empty:SetShown(#sorted == 0)
    for i, e in ipairs(sorted) do
        local r = ow.rows[i] or makeOwedRow(i)
        r.id, r.key = e.id, e.key
        r:Show()
        r.iconFrame.link = e.link
        r.icon:SetTexture(iconOf(e.link))
        r.name:SetText(e.link)
        local st = M.OwedStatus(e)
        r.status:SetText("for " .. classHex(groupClass(e.key)) .. tostring(e.name) .. "|r  |cff8c919c-|r  " .. (STATUS_TEXT[st] or ""))
        r.trade:SetShown(st == "ready" or st == "far")
    end
    for i = #sorted + 1, #ow.rows do ow.rows[i]:Hide() end
    f.list:SetContentHeight(math.max(OW_LIST_H, #sorted * OW_ROW))
end

function UI.ShowOwed()
    if not ow.frame then buildOwed() end
    ow.frame:Show()
    front(ow.frame)
    UI.RefreshOwed()
end
function UI.ToggleOwed()
    if not ow.frame then buildOwed() end
    if ow.frame:IsShown() then ow.frame:Hide() else UI.ShowOwed() end
end
