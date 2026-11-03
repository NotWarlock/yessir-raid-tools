-- PageEncounters.lua: the "Fights" page. Pulls, kills and best times per boss.
local addonName, ns = ...
local W = ns.W
local C = W.C
local PAGE_W, BODY_H = ns.PAGE_W, ns.BODY_H
local E = ns.Encounters

local ep = { rows = {}, offset = 0 }
ns.ui.fights = ep
local ROWS = 15
local ROW_H = 28

local function build(page)
    local card = W.Card(page, "Boss statistics", PAGE_W, BODY_H)
    card:SetPoint("TOPLEFT", 0, 0)
    local inner = PAGE_W - 28
    local cols = { { "BOSS", 0, 200 }, { "MODE", 204, 120 }, { "PULLS", 328, 50 }, { "KILLS", 382, 50 },
        { "BEST", 436, 60 }, { "LAST", 500, 110 }, { "FIRST KILL", 614, 110 } }
    for _, c in ipairs(cols) do
        local h = W.Text(card, 10, C.dim)
        h:SetPoint("TOPLEFT", 18 + c[2], -34)
        h:SetText(c[1])
    end
    for i = 1, ROWS do
        local r = CreateFrame("Frame", nil, card)
        r:SetSize(inner, ROW_H)
        r:SetPoint("TOPLEFT", 14, -52 - (i - 1) * ROW_H)
        r.bg = W.Rect(r, "BACKGROUND", { 1, 1, 1, i % 2 == 0 and 0.03 or 0 })
        r.bg:SetAllPoints()
        r.f = {}
        for k, c in ipairs(cols) do
            local t = W.Text(r, 12, k == 1 and C.text or C.dim)
            t:SetPoint("LEFT", c[2] + 4, 0)
            t:SetWidth(c[3])
            t:SetJustifyH("LEFT")
            r.f[k] = t
        end
        ep.rows[i] = r
    end
    ep.empty = W.Text(card, 11, C.dim)
    ep.empty:SetPoint("TOPLEFT", 14, -64)
    ep.empty:SetWidth(inner)
    ep.empty:SetText("Nothing recorded yet. Fights are logged automatically when you pull a raid boss.")
    card:EnableMouseWheel(true)
    card:SetScript("OnMouseWheel", function(_, delta)
        ep.offset = math.max(0, math.min(ep.offset - delta * 2, math.max(0, #E.List() - ROWS)))
        ns.RefreshEncounters()
    end)
    ep.print = W.Button(card, "Print to chat window", 170, function() E.Report() end)
    ep.print:SetPoint("BOTTOMLEFT", 14, 14)
    ep.reset = W.Button(card, "Reset statistics", 140, function()
        W.Confirm("Delete all recorded fights?", function() E.Reset() end)
    end)
    ep.reset:SetPoint("LEFT", ep.print, "RIGHT", 8, 0)
end

function ns.RefreshEncounters()
    if not ep.print then return end
    local l = E.List()
    ep.empty:SetShown(#l == 0)
    for i = 1, ROWS do
        local r, b = ep.rows[i], l[i + ep.offset]
        if b then
            r:Show()
            r.f[1]:SetText(b.name or "")
            r.f[2]:SetText(E.DifficultyName(b.diff))
            r.f[3]:SetText(tostring(b.pulls or 0))
            r.f[4]:SetText(tostring(b.kills or 0))
            r.f[5]:SetText(b.bestDur and E.FormatTime(b.bestDur) or "-")
            r.f[6]:SetText(b.lastDur and (E.FormatTime(b.lastDur) .. (b.lastKill and " kill" or " wipe")) or "-")
            r.f[7]:SetText(b.firstKill and date and date("%d %b %Y", b.firstKill) or "-")
        else
            r:Hide()
        end
    end
end

ns.RegisterPage({ key = "fights", label = "Fights", title = "Fight statistics", sub = "Pulls, kills and best times for every boss you fight.", order = 64,
    build = build, refresh = function() ns.RefreshEncounters() end })
