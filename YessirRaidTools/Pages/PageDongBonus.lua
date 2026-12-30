-- PageDongBonus.lua: "Dong bonuses" (guild leadership). Officers and the guild master give a character a permanent
-- percentage bonus to their #dong length and/or girth. The bonus is applied by every addon and shared with the guild.
local addonName, ns = ...
local W = ns.W
local C = W.C
local PAGE_W, BODY_H = ns.PAGE_W, ns.BODY_H
local M = ns.Meme

local bp = { rows = {}, which = "both" }
ns.ui.dongbonus = bp
local ROW_H = 26

local function pct()
    return tonumber(bp.pct and bp.pct.edit:GetText())
end

local function makeRow(i)
    local r = CreateFrame("Frame", nil, bp.list.content)
    r:SetSize(PAGE_W - 12, ROW_H)
    r:SetPoint("TOPLEFT", 0, -(i - 1) * ROW_H)
    r.name = W.Text(r, 11, C.text)
    r.name:SetPoint("LEFT", 4, 0)
    r.name:SetWidth(220)
    r.len = W.Text(r, 11, C.text)
    r.len:SetPoint("LEFT", 240, 0)
    r.gir = W.Text(r, 11, C.text)
    r.gir:SetPoint("LEFT", 340, 0)
    r.del = W.Button(r, "Remove", 80, function()
        if r.key and M.SetBonus(r.key, "both", 0) then ns.RefreshDongBonus() end
    end)
    r.del:SetPoint("LEFT", 450, 0)
    return r
end

local function build(page)
    local help = W.Text(page, 11, C.dim)
    help:SetPoint("TOPLEFT", 0, 0)
    help:SetWidth(PAGE_W - 8)
    help:SetText("A bonus is permanent for that character and is used by whoever answers #dong, #longdong or #widewang. Use a negative number (down to -99) to shrink instead. Nothing is said about it in chat. It is shared with the whole guild automatically, and only accepted from officers.")

    local l1 = W.Text(page, 12, C.text)
    bp.l1 = l1
    l1:SetPoint("TOPLEFT", 0, -50)
    l1:SetText("Character")
    bp.name = W.Input(page, 170, false)
    bp.name:SetPoint("LEFT", l1, "RIGHT", 12, 0)
    bp.name.edit:SetMaxLetters(30)

    bp.seg = W.Segmented(page, 210, { { key = "length", label = "Length" }, { key = "girth", label = "Girth" }, { key = "both", label = "Both" } },
        function() return bp.which end, function(k) bp.which = k end)
    bp.seg:SetPoint("LEFT", bp.name, "RIGHT", 14, 0)
    bp.seg:Refresh()

    local l2 = W.Text(page, 12, C.text)
    bp.l2 = l2
    l2:SetPoint("LEFT", bp.seg, "RIGHT", 14, 0)
    l2:SetText("Bonus %")
    bp.pct = W.Input(page, 52, false)   -- not numeric-only: a shrink is typed as -30
    bp.pct:SetPoint("LEFT", l2, "RIGHT", 8, 0)
    bp.pct.edit:SetMaxLetters(4)
    bp.pct.edit:SetText("5")

    bp.add = W.Button(page, "Add / update", 120, function()
        local name = string.gsub(bp.name.edit:GetText() or "", "^%s+", "")
        name = string.gsub(name, "%s+$", "")
        if name == "" then bp.status:SetText("Type the character's name.") return end
        local p = pct()
        if not p then bp.status:SetText("Type a bonus percentage.") return end
        if M.SetBonus(name, bp.which, p) then
            bp.status:SetText(string.format("Saved for %s and sent to the guild.", name))
            bp.name.edit:SetText("")
        else
            bp.status:SetText("Not saved (officers only, -99 to 100 percent).")
        end
        ns.RefreshDongBonus()
    end, true)
    bp.add:SetPoint("TOPLEFT", 0, -88)
    bp.sync = W.Button(page, "Ask guild for the list", 170, function()
        M.AskBonuses()
        bp.status:SetText("Asked the guild. Officers will answer in a few seconds.")
    end)
    bp.sync:SetPoint("LEFT", bp.add, "RIGHT", 8, 0)
    bp.notice = W.Text(page, 12, C.dim)
    bp.notice:SetPoint("TOPLEFT", 0, -50)
    bp.notice:SetWidth(PAGE_W - 8)
    bp.notice:SetText("Only officers and the guild master can set bonuses. The list below is what your addon currently knows.")
    bp.notice:Hide()
    bp.status = W.Text(page, 11, C.dim)
    bp.status:SetPoint("LEFT", bp.sync, "RIGHT", 14, 0)

    for _, h in ipairs({ { "CHARACTER", 4 }, { "LENGTH", 240 }, { "GIRTH", 340 } }) do
        local t = W.Text(page, 10, C.dim)
        t:SetPoint("TOPLEFT", h[2], -132)
        t:SetText(h[1])
    end
    bp.list = W.ScrollArea(page, PAGE_W, BODY_H - 152)
    bp.list:SetPoint("TOPLEFT", 0, -148)
    bp.empty = W.Text(page, 12, C.dim)
    bp.empty:SetPoint("TOPLEFT", 4, -160)
    bp.empty:SetWidth(PAGE_W - 20)
    if C_GuildInfo and C_GuildInfo.GuildRoster then pcall(C_GuildInfo.GuildRoster) elseif GuildRoster then pcall(GuildRoster) end
    if C_Timer and C_Timer.After then C_Timer.After(2, function() ns.RefreshDongBonus() end) end
end

function ns.RefreshDongBonus()
    if not bp.add then return end
    local officer = M.CanSetBonus()
    local rows = M.BonusRows()
    for i = 1, #rows do
        local r = bp.rows[i]
        if not r then r = makeRow(i) bp.rows[i] = r end
        local e = rows[i]
        r.key = e.key
        r:Show()
        r.name:SetText(e.name)
        r.len:SetText(e.len > 0 and ("+" .. e.len .. "%") or e.len < 0 and ("|cffe0645c" .. e.len .. "%|r") or "|cff8c919c-|r")
        r.gir:SetText(e.girth > 0 and ("+" .. e.girth .. "%") or e.girth < 0 and ("|cffe0645c" .. e.girth .. "%|r") or "|cff8c919c-|r")
        r.del:SetShown(officer)
    end
    for i = #rows + 1, #bp.rows do bp.rows[i]:Hide() end
    bp.list:SetContentHeight(math.max(#rows * ROW_H, 10))
    bp.add:SetShown(officer)
    for _, w in ipairs({ bp.l1, bp.name, bp.seg, bp.l2, bp.pct }) do w:SetShown(officer) end
    if officer then
        bp.empty:SetText(#rows == 0 and "No bonuses yet. Type a character, pick length, girth or both, and press Add / update." or "")
    else
        bp.empty:SetText(#rows == 0 and "No bonuses known yet." or "")
    end
    bp.empty:SetShown(#rows == 0)
    bp.notice:SetShown(not officer)
    bp.sync:SetShown(true)
end

ns.RegisterPage({ key = "dongbonus", label = "Dong bonuses", title = "Dong bonuses", sub = "Permanent #dong length and girth bonuses. Officers only.", order = 86,
    build = build, refresh = function() ns.RefreshDongBonus() end })
