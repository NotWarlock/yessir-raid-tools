-- PageVisual.lua: the "Visual notes" page: draw on a raid map, save, send and receive the picture.
local addonName, ns = ...
local W = ns.W
local C = W.C
local PAGE_W, BODY_H = ns.PAGE_W, ns.BODY_H
local V, M = ns.V, ns.Maps

local vp = { w = 600, h = 400 }
ns.ui.visual = vp

local sel, selItem = nil, nil
local tool = { kind = "select" }
local colorIdx, sizeVal = 1, 40
local undo = {}
local loading = false
local drag
local ICONS_TEX = "Interface\\TargetingFrame\\UI-RaidTargetingIcons"
local MAX_CW, MAX_CH = PAGE_W - 28, 336

local function db() return ns.db or {} end
local function current() return sel and V.Get(sel) or nil end
local function clamp(v, lo, hi) if v < lo then return lo elseif v > hi then return hi end return v end
local function thick() return clamp(math.floor(sizeVal / 12 + 0.5), 1, 12) end

local function pushUndo()
    local n = current()
    if not n then return end
    undo[#undo + 1] = V.CopyItems(n.items)
    if #undo > 30 then table.remove(undo, 1) end
end

-- ------------------------------------------------------------------ drawing
local cv  -- the canvas button
local pools, used = {}, {}

local function take(kind, make)
    local list = pools[kind]
    if not list then list = {} pools[kind] = list end
    local n = (used[kind] or 0) + 1
    used[kind] = n
    local o = list[n]
    if not o then o = make() list[n] = o end
    o:Show()
    return o
end

local function rect(x, y, w, h, color, alpha)
    local t = take("rect", function() return cv:CreateTexture(nil, "ARTWORK", nil, 1) end)
    t:ClearAllPoints()
    t:SetTexCoord(0, 1, 0, 1)
    t:SetPoint("TOPLEFT", cv, "TOPLEFT", x, -y)
    t:SetSize(math.max(1, w), math.max(1, h))
    t:SetColorTexture(color[1], color[2], color[3], alpha or 1)
    return t
end

local function line(x1, y1, x2, y2, color, th)
    if cv.CreateLine then
        local l = take("line", function() return cv:CreateLine(nil, "OVERLAY") end)
        l:SetThickness(th)
        l:SetColorTexture(color[1], color[2], color[3], 1)
        l:SetStartPoint("TOPLEFT", cv, x1, -y1)
        l:SetEndPoint("TOPLEFT", cv, x2, -y2)
    else
        local len = math.sqrt((x2 - x1) ^ 2 + (y2 - y1) ^ 2)
        local steps = math.max(1, math.floor(len / math.max(1, th / 2)))
        for i = 0, steps do
            local f = i / steps
            rect(x1 + (x2 - x1) * f - th / 2, y1 + (y2 - y1) * f - th / 2, th, th, color)
        end
    end
end

local function label(x, y, size, color, text, outline)
    local fs = take("font", function() return cv:CreateFontString(nil, "OVERLAY") end)
    fs:ClearAllPoints()
    fs:SetFont(W.FONT, size, outline and "OUTLINE" or "")
    fs:SetTextColor(color[1], color[2], color[3], 1)
    fs:SetPoint("CENTER", cv, "TOPLEFT", x, -y)
    fs:SetText(text)
end

local function bounds(it)
    local w, h = vp.w, vp.h
    local sx, sy = w / 1000, h / 1000
    if it.t == "i" or it.t == "r" then
        local half = it.s * sx / 2
        return it.x * sx - half, it.y * sy - half, it.x * sx + half, it.y * sy + half
    elseif it.t == "f" then
        local x1, y1, x2, y2 = 1000, 1000, 0, 0
        for k = 1, #it.pts, 2 do
            x1, x2 = math.min(x1, it.pts[k]), math.max(x2, it.pts[k])
            y1, y2 = math.min(y1, it.pts[k + 1]), math.max(y2, it.pts[k + 1])
        end
        return x1 * sx, y1 * sy, x2 * sx, y2 * sy
    elseif it.t == "l" or it.t == "b" then
        return math.min(it.x1, it.x2) * sx, math.min(it.y1, it.y2) * sy, math.max(it.x1, it.x2) * sx, math.max(it.y1, it.y2) * sy
    elseif it.t == "o" then
        local r = it.rad * sx
        return it.x * sx - r, it.y * sy - r, it.x * sx + r, it.y * sy + r
    elseif it.t == "t" then
        local fpx = V.TextPx(it.s, w)
        local tw = math.max(1, #(it.text or "")) * fpx * 0.55
        return it.x * sx - tw / 2, it.y * sy - fpx / 2, it.x * sx + tw / 2, it.y * sy + fpx / 2
    end
    return 0, 0, 0, 0
end

local function drawItem(it)
    local sx, sy = vp.w / 1000, vp.h / 1000
    if it.t == "i" then
        local s = it.s * sx
        local t = take("icon", function() return cv:CreateTexture(nil, "OVERLAY", nil, 2) end)
        t:ClearAllPoints()
        t:SetTexture(ICONS_TEX)
        local col, row = (it.id - 1) % 4, math.floor((it.id - 1) / 4)
        t:SetTexCoord(col * 0.25, col * 0.25 + 0.25, row * 0.25, row * 0.25 + 0.25)
        t:SetSize(s, s)
        t:SetPoint("CENTER", cv, "TOPLEFT", it.x * sx, -it.y * sy)
    elseif it.t == "r" then
        local s = it.s * sx
        local x, y = it.x * sx, it.y * sy
        rect(x - s / 2 - 1, y - s / 2 - 1, s + 2, s + 2, { 0, 0, 0 }, 1)
        rect(x - s / 2, y - s / 2, s, s, V.ROLE_COLOR[it.r], 1)
        label(x, y, math.max(8, math.floor(s * 0.62)), { 1, 1, 1 }, it.r, true)
    elseif it.t == "l" then
        local col = V.PALETTE[it.c] or V.PALETTE[1]
        local x1, y1, x2, y2 = it.x1 * sx, it.y1 * sy, it.x2 * sx, it.y2 * sy
        line(x1, y1, x2, y2, col, it.w)
        if it.a == 1 then
            local ang = math.atan2(y2 - y1, x2 - x1)
            local len = 8 + it.w * 2
            for _, d in ipairs({ 2.6, -2.6 }) do
                line(x2, y2, x2 + math.cos(ang + d) * len, y2 + math.sin(ang + d) * len, col, it.w)
            end
        end
    elseif it.t == "f" then
        local col = V.PALETTE[it.c] or V.PALETTE[1]
        local p = it.pts
        for k = 1, #p - 3, 2 do
            line(p[k] * sx, p[k + 1] * sy, p[k + 2] * sx, p[k + 3] * sy, col, it.w)
        end
    elseif it.t == "o" then
        local col = V.PALETTE[it.c] or V.PALETTE[1]
        local cx, cy, r = it.x * sx, it.y * sy, it.rad * sx
        local seg = 36
        for k = 0, seg - 1 do
            local a1, a2 = k / seg * 2 * math.pi, (k + 1) / seg * 2 * math.pi
            line(cx + math.cos(a1) * r, cy + math.sin(a1) * r, cx + math.cos(a2) * r, cy + math.sin(a2) * r, col, it.w)
        end
    elseif it.t == "b" then
        local col = V.PALETTE[it.c] or V.PALETTE[1]
        local x1, y1, x2, y2 = bounds(it)
        local w = it.w
        rect(x1, y1, x2 - x1, w, col) rect(x1, y2 - w, x2 - x1, w, col)
        rect(x1, y1, w, y2 - y1, col) rect(x2 - w, y1, w, y2 - y1, col)
    elseif it.t == "t" then
        label(it.x * sx, it.y * sy, V.TextPx(it.s, vp.w), V.PALETTE[it.c] or V.PALETTE[2], it.text or "", true)
    end
end

local function drawBody(n, res, selected)
    -- background
    if res and res.kind == "tiles" then
        for _, r in ipairs(res.rects) do
            local tex = res.textures[r.idx]
            if tex then
                local t = take("tile", function() return cv:CreateTexture(nil, "BACKGROUND", nil, 1) end)
                t:ClearAllPoints()
                t:SetTexture(tex)
                t:SetTexCoord(0, r.u, 0, r.v)
                t:SetPoint("TOPLEFT", cv, "TOPLEFT", r.x * vp.w, -r.y * vp.h)
                t:SetSize(r.w * vp.w, r.h * vp.h)
            end
        end
    elseif res and res.kind == "image" then
        local t = take("tile", function() return cv:CreateTexture(nil, "BACKGROUND", nil, 1) end)
        t:ClearAllPoints()
        t:SetTexture(res.path)
        t:SetTexCoord(0, 1, 0, 1)
        t:SetAllPoints(cv)
    else
        for k = 1, 9 do
            local g = take("grid", function() return cv:CreateTexture(nil, "BACKGROUND", nil, 2) end)
            g:ClearAllPoints() g:SetColorTexture(1, 1, 1, 0.07)
            g:SetPoint("TOPLEFT", cv, "TOPLEFT", k * vp.w / 10, 0) g:SetSize(1, vp.h)
            local h = take("grid", function() return cv:CreateTexture(nil, "BACKGROUND", nil, 2) end)
            h:ClearAllPoints() h:SetColorTexture(1, 1, 1, 0.07)
            h:SetPoint("TOPLEFT", cv, "TOPLEFT", 0, -k * vp.h / 10) h:SetSize(vp.w, 1)
        end
    end
    if n then
        for _, it in ipairs(n.items) do drawItem(it) end
        if selected then
            local x1, y1, x2, y2 = bounds(selected)
            local r, g, b = W.Accent()
            local col = { r, g, b }
            x1, y1, x2, y2 = x1 - 4, y1 - 4, x2 + 4, y2 + 4
            rect(x1, y1, x2 - x1, 1, col) rect(x1, y2, x2 - x1, 1, col)
            rect(x1, y1, 1, y2 - y1, col) rect(x2, y1, 1, y2 - y1, col)
        end
    end
    for kind, list in pairs(pools) do
        for i = (used[kind] or 0) + 1, #list do list[i]:Hide() end
    end
end

-- Draw a note into any canvas context { cv, pools, w, h }. Used by the editor and by the on-screen copy.
local function drawNote(ctx, n, res, selected)
    local s_cv, s_pools, s_used, s_w, s_h = cv, pools, used, vp.w, vp.h
    cv, pools, used, vp.w, vp.h = ctx.cv, ctx.pools, {}, ctx.w, ctx.h
    local ok, err = pcall(drawBody, n, res, selected)
    cv, pools, used, vp.w, vp.h = s_cv, s_pools, s_used, s_w, s_h
    if not ok then error(err, 0) end
end

local mainCtx
local overlayV   -- the on-screen copy (defined below)

-- While a stroke is being drawn the freehand line is added segment by segment on top of the note (nothing else is redrawn);
-- when the mouse is released the whole note is drawn once. The pool is separate from the note's own pools.
local live = { pool = {}, n = 0 }
local function liveClear()
    for i = 1, live.n do live.pool[i]:Hide() end
    live.n = 0
end
local function liveSeg(x1, y1, x2, y2, color, th)
    if not (cv and cv.CreateLine) then return false end
    local n = live.n + 1
    local l = live.pool[n]
    if not l then l = cv:CreateLine(nil, "OVERLAY") live.pool[n] = l end
    live.n = n
    l:SetThickness(th)
    l:SetColorTexture(color[1], color[2], color[3], 1)
    l:SetStartPoint("TOPLEFT", cv, x1, -y1)
    l:SetEndPoint("TOPLEFT", cv, x2, -y2)
    l:Show()
    return true
end

local lastOverlayAt = -1
local function render(dragging)
    if dragging then
        -- during a drag: redraw the note, but refresh the on-screen copy only a few times a second
        if not cv or not mainCtx then return end
        mainCtx.w, mainCtx.h = vp.w, vp.h
        local n0 = current()
        drawNote(mainCtx, n0, vp.res, selItem)
        local t = (GetTime and GetTime()) or 0
        if overlayV and overlayV:IsShown() and n0 and overlayV.noteId == n0.id and ns.RefreshVisualOverlay and t - lastOverlayAt > 0.12 then
            lastOverlayAt = t
            ns.RefreshVisualOverlay(true)
        end
        return
    end
    if not cv or not mainCtx then return end
    mainCtx.w, mainCtx.h = vp.w, vp.h
    local n = current()
    drawNote(mainCtx, n, vp.res, selItem)
    if vp.hint then vp.hint:SetShown(n == nil) end
    if overlayV and overlayV:IsShown() and n and overlayV.noteId == n.id and ns.RefreshVisualOverlay then ns.RefreshVisualOverlay(true) end
end


-- ------------------------------------------------------------------ mouse
local function cursor()
    local x, y = GetCursorPosition()
    local s = cv:GetEffectiveScale()
    local l, t = cv:GetLeft(), cv:GetTop()
    if not (type(x) == "number" and l and t and s and s > 0) then return nil end
    return x / s - l, t - y / s
end

local function itemStillThere(it)
    local n = current()
    if not n then return false end
    for _, x in ipairs(n.items) do if x == it then return true end end
    return false
end

local function endDrag()
    if not drag then return end
    cv:SetScript("OnUpdate", nil)
    liveClear()
    local n = current()
    if drag.mode == "create" and n then
        local it = drag.item
        if it.t == "f" and #it.pts > V.MAX_PTS * 2 then it.pts = V.Simplify(it.pts, V.MAX_PTS) end
        local tiny
        if it.t == "l" or it.t == "b" then tiny = math.abs(it.x2 - it.x1) + math.abs(it.y2 - it.y1) < 10
        elseif it.t == "o" then tiny = it.rad < 8
        elseif it.t == "f" then tiny = #it.pts < 4 end
        if tiny then
            for i, x in ipairs(n.items) do if x == it then table.remove(n.items, i) break end end
            table.remove(undo)
            if selItem == it then selItem = nil end
        end
    end
    if n then n.t = (time and time()) or n.t end
    drag = nil
    render()
end

local function onUpdate()
    if not drag then return end
    local cx, cy = cursor()
    if not cx then return end
    local it = drag.item
    -- freehand: add every stretch the mouse covered since the last frame, drawn on its own (no full redraw)
    if drag.mode == "create" and it.t == "f" then
        local dx, dy = cx - drag.lpx, cy - drag.lpy
        if dx * dx + dy * dy < 4 then return end                   -- less than 2 pixels: nothing to add
        local p = it.pts
        if #p >= V.MAX_RAW * 2 then return end
        local ux, uy = clamp(cx / vp.w * 1000, 0, 1000), clamp(cy / vp.h * 1000, 0, 1000)
        p[#p + 1], p[#p + 2] = ux, uy
        local col = V.PALETTE[it.c] or V.PALETTE[1]
        if liveSeg(drag.lpx, drag.lpy, cx, cy, col, it.w) then
            drag.lpx, drag.lpy = cx, cy
        else
            drag.lpx, drag.lpy = cx, cy
            render(true)
        end
        return
    end
    -- everything else: nothing to do while the mouse has not moved
    if cx == drag.mx and cy == drag.my then return end
    drag.mx, drag.my = cx, cy
    local ux, uy = clamp(cx / vp.w * 1000, 0, 1000), clamp(cy / vp.h * 1000, 0, 1000)
    if drag.mode == "move" then
        -- the item stops at the edge as one piece; only advance the grab point by what it really moved
        local ax, ay = V.Move(it, (cx - drag.cx) / vp.w * 1000, (cy - drag.cy) / vp.h * 1000)
        drag.cx, drag.cy = drag.cx + ax * vp.w / 1000, drag.cy + ay * vp.h / 1000
    else
        if it.t == "l" or it.t == "b" then it.x2, it.y2 = ux, uy
        elseif it.t == "o" then
            local dx, dy = (ux - it.x) * vp.w / 1000, (uy - it.y) * vp.h / 1000
            it.rad = clamp(math.sqrt(dx * dx + dy * dy) / vp.w * 1000, 4, 1000)
        end
    end
    render(true)
end

local function addItem(it)
    local n = current()
    if not n then return false end
    if #n.items >= V.MAX_ITEMS then ns.Print("That note has the maximum number of items.") return false end
    pushUndo()
    n.items[#n.items + 1] = it
    selItem = it
    return true
end

local function onMouseDown(_, button)
    local n = current()
    local cx, cy = cursor()
    if not n or not cx then return end
    local ux, uy = clamp(cx / vp.w * 1000, 0, 1000), clamp(cy / vp.h * 1000, 0, 1000)
    if button == "RightButton" then
        local hit = V.HitTest(n.items, cx, cy, vp.w, vp.h)
        if hit then
            pushUndo()
            if selItem == n.items[hit] then selItem = nil end
            table.remove(n.items, hit)
            render()
        end
        return
    end
    if button ~= "LeftButton" then return end
    local k = tool.kind
    if k == "select" then
        local hit = V.HitTest(n.items, cx, cy, vp.w, vp.h)
        selItem = hit and n.items[hit] or nil
        if selItem then
            pushUndo()
            drag = { mode = "move", item = selItem, cx = cx, cy = cy }
            cv:SetScript("OnUpdate", onUpdate)
        end
        render()
    elseif k == "line" or k == "arrow" then
        local it = { t = "l", x1 = ux, y1 = uy, x2 = ux, y2 = uy, c = colorIdx, w = thick(), a = (k == "arrow") and 1 or 0 }
        if addItem(it) then drag = { mode = "create", item = it } cv:SetScript("OnUpdate", onUpdate) end
    elseif k == "free" then
        local it = { t = "f", c = colorIdx, w = thick(), pts = { ux, uy } }
        if addItem(it) then drag = { mode = "create", item = it, lpx = cx, lpy = cy } cv:SetScript("OnUpdate", onUpdate) end
    elseif k == "box" then
        local it = { t = "b", x1 = ux, y1 = uy, x2 = ux, y2 = uy, c = colorIdx, w = thick() }
        if addItem(it) then drag = { mode = "create", item = it } cv:SetScript("OnUpdate", onUpdate) end
    elseif k == "circle" then
        local it = { t = "o", x = ux, y = uy, rad = 4, c = colorIdx, w = thick() }
        if addItem(it) then drag = { mode = "create", item = it } cv:SetScript("OnUpdate", onUpdate) end
    elseif k == "icon" then
        addItem({ t = "i", x = ux, y = uy, id = tool.id, s = sizeVal })
        n.t = (time and time()) or n.t
        render()
    elseif k == "role" then
        addItem({ t = "r", x = ux, y = uy, r = tool.id, s = sizeVal })
        n.t = (time and time()) or n.t
        render()
    elseif k == "text" then
        W.Prompt("Text to place on the map", "", function(text)
            text = string.sub(text or "", 1, 80)
            if text == "" or current() ~= n then return end
            addItem({ t = "t", x = ux, y = uy, c = colorIdx, s = sizeVal, text = text })
            ns.RefreshVisual()
        end)
    end
end

-- ------------------------------------------------------------------ notes
local function selectNote(id)
    sel, selItem, undo = id, nil, {}
    local n = current()
    if n then n.unread = nil end
    vp.resKey = nil
    ns.RefreshVisual()
end

local function newNote()
    local n = V.Add({ title = "New visual note", map = "grid", items = {} })
    selectNote(n.id)
end

-- A raid leader or assistant sent a visual note while I am in a raid: a small popup with View and Dismiss.
local newPopup, newCount = nil, 0
local function showNewVisualPopup(note)
    if not (CreateFrame and UIParent) then return end
    if not newPopup then
        local p = W.Box(UIParent, C.card, C.border, "YessirRaidToolsNewVisualPopup")
        p:SetSize(440, 96)
        p:SetPoint("TOP", UIParent, "TOP", 0, -170)
        p:SetFrameStrata("FULLSCREEN_DIALOG")
        p:EnableMouse(true)
        p.title = W.Text(p, 14, C.text)
        p.title:SetPoint("TOPLEFT", 16, -12)
        p.body = W.Text(p, 12, C.text)
        p.body:SetPoint("TOPLEFT", 16, -34)
        p.body:SetWidth(408)
        p.view = W.Button(p, "View", 120, function()
            local id = p.noteId
            p:Hide()
            if id and V.Get(id) then selectNote(id) ns.ShowUI("visual") end
        end)
        p.view:SetPoint("BOTTOMLEFT", 16, 10)
        p.dismiss = W.Button(p, "Dismiss", 120, function() p:Hide() end, true)
        p.dismiss:SetPoint("LEFT", p.view, "RIGHT", 8, 0)
        p:Hide()
        newPopup = p
    end
    newCount = (newPopup:IsShown() and newCount or 0) + 1
    newPopup.noteId = note.id
    newPopup.title:SetText(newCount > 1 and string.format("%d new visual notes", newCount) or "New visual note")
    newPopup.body:SetText(string.format("%s sent \"%s\"%s.", note.from or "A raid leader", note.title or "a visual note",
        newCount > 1 and " (latest shown)" or ""))
    local stamp = (GetTime and GetTime()) or 0
    newPopup.shownAt = stamp
    newPopup:Show()
    if C_Timer and C_Timer.After then
        C_Timer.After(120, function() if newPopup and newPopup.shownAt == stamp then newPopup:Hide() end end)
    end
end

function ns.OnVisualReceived(note, tier)
    local rule = ns.NoteRule(tier)
    local opened = false
    if rule.open then
        sel, selItem, undo, vp.resKey = note.id, nil, {}, nil
        ns.ShowUI("visual")
        opened = true
    elseif ns.IsUIShown() and ns.CurrentPage() == "visual" then
        ns.RefreshVisual()
    end
    if rule.pin then ns.ShowVisualOverlay(note) end
    if tier == "leader" and not opened and db().visualPopup ~= false and IsInRaid and IsInRaid() then
        showNewVisualPopup(note)
    end
end

local function setMap(key)
    local n = current()
    if not n then return end
    n.map = key
    vp.resKey = nil
    ns.RefreshVisual()
end

local function applyToSelected(field, value)
    if not selItem or not itemStillThere(selItem) then return end
    if field == "color" then pushUndo() end
    if field == "color" and selItem.c then selItem.c = value
    elseif field == "size" then
        if selItem.t == "i" or selItem.t == "r" or selItem.t == "t" then selItem.s = value
        elseif selItem.w then selItem.w = thick() end
    end
    render()
end

-- ------------------------------------------------------------------ on-screen copy
local TITLE_H, DEF_VW = 22, 380

local function buildVisualOverlay()
    local f = W.Box(UIParent, { 0, 0, 0, 0 }, C.border, "YessirRaidToolsVisual")
    f.bgTex = W.Rect(f, "BACKGROUND", { 0.076, 0.057, 0.046, 0.92 })
    f.bgTex:SetPoint("TOPLEFT", 1, -1)
    f.bgTex:SetPoint("BOTTOMRIGHT", -1, 1)
    f:SetSize(db().visW or DEF_VW, 260)
    f:SetFrameStrata("BACKGROUND")
    f:SetMovable(true)
    f:EnableMouse(true)
    f:SetClampedToScreen(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function() if not db().visLocked then f:StartMoving() end end)
    f:SetScript("OnDragStop", function()
        f:StopMovingOrSizing()
        local point, _, relPoint, x, y = f:GetPoint()
        if ns.db and type(x) == "number" then ns.db.overlayV = { point = point, relPoint = relPoint, x = x, y = y } end
    end)
    local pos = db().overlayV
    f:ClearAllPoints()
    if pos and pos.point then f:SetPoint(pos.point, UIParent, pos.relPoint or pos.point, pos.x or 0, pos.y or 0)
    else f:SetPoint("CENTER", UIParent, "CENTER", -360, 80) end
    local bar = f:CreateTexture(nil, "OVERLAY")
    bar:SetPoint("TOPLEFT", 1, -1)
    bar:SetPoint("TOPRIGHT", -1, -1)
    bar:SetHeight(2)
    W.OnAccent(function() local r, g, b = W.Accent() bar:SetColorTexture(r, g, b, 1) end)
    f.bar = bar
    f.title = W.Text(f, 12, C.text)
    f.title:SetPoint("TOPLEFT", 8, -6)
    f.title:SetPoint("TOPRIGHT", -72, -6)
    W.OnAccent(function() local r, g, b = W.Accent() f.title:SetTextColor(r, g, b, 1) end)
    f.canvas = CreateFrame("Frame", nil, f)
    f.canvas:SetPoint("TOPLEFT", 1, -TITLE_H)
    f.ctx = { cv = f.canvas, pools = {}, w = DEF_VW - 2, h = 200 }
    local close = CreateFrame("Button", nil, f)
    close:SetSize(20, 20)
    close:SetPoint("TOPRIGHT", -3, -2)
    close.text = W.Text(close, 12, C.dim)
    close.text:SetPoint("CENTER", 0, 0)
    close.text:SetText("X")
    close:SetScript("OnEnter", function() close.text:SetTextColor(C.bad[1], C.bad[2], C.bad[3], 1) end)
    close:SetScript("OnLeave", function() close.text:SetTextColor(C.dim[1], C.dim[2], C.dim[3], 1) end)
    close:SetScript("OnClick", function() f.wanted = false f:Hide() if ns.RefreshPinToggles then ns.RefreshPinToggles() end end)
    ns.AddLockButton(f, 26, -3, "visLocked")
    -- grip: width follows the cursor, height follows the map's shape
    local grip = CreateFrame("Button", nil, f)
    grip:SetSize(16, 16)
    grip:SetPoint("BOTTOMRIGHT", -1, 1)
    grip:SetFrameLevel(f:GetFrameLevel() + 10)
    for k = 1, 3 do
        local t = grip:CreateTexture(nil, "OVERLAY")
        t:SetSize(2, 2 + k * 3)
        t:SetPoint("BOTTOMRIGHT", -3 - (3 - k) * 3, 3)
        t:SetColorTexture(1, 1, 1, 0.8)
    end
    grip:SetScript("OnMouseDown", function()
        if db().visLocked then return end
        local x0 = GetCursorPosition()
        local w0 = f:GetWidth()
        local es = f:GetEffectiveScale()
        if type(x0) ~= "number" or type(w0) ~= "number" or type(es) ~= "number" or es <= 0 then return end
        grip:SetScript("OnUpdate", function()
            local x = GetCursorPosition()
            if type(x) ~= "number" then return end
            f:SetWidth(clamp(w0 + (x - x0) / es, 180, 1100))
            ns.RefreshVisualOverlay(true)
        end)
    end)
    local function stop()
        grip:SetScript("OnUpdate", nil)
        local w = f:GetWidth()
        if ns.db and type(w) == "number" then ns.db.visW = math.floor(w + 0.5) end
    end
    grip:SetScript("OnMouseUp", stop)
    grip:SetScript("OnHide", function() grip:SetScript("OnUpdate", nil) end)
    f.grip = grip
    f:Hide()
    ns.overlayFrames = ns.overlayFrames or {}
    ns.overlayFrames[#ns.overlayFrames + 1] = f
    return f
end

-- light = true: keep the resolved map if it has not changed.
function ns.RefreshVisualOverlay(light)
    local f = overlayV
    if not f then return end
    local n = f.noteId and V.Get(f.noteId)
    if not n then f.wanted = false f:Hide() return end
    if not (light and f.res and f.mapKey == n.map) then
        f.res = M.Resolve(n.map)
        f.mapKey = n.map
    end
    local aspect = f.res.aspect or 1.6
    local w = f:GetWidth()
    if type(w) ~= "number" or w < 50 then w = db().visW or DEF_VW end
    local cw = w - 2
    local ch = cw / aspect
    f:SetHeight(ch + TITLE_H + 1)
    f.canvas:SetSize(cw, ch)
    f.title:SetText(n.title or "")
    ns.ApplyOverlayLook(f)
    f.ctx.w, f.ctx.h = cw, ch
    drawNote(f.ctx, n, f.res, nil)
end

function ns.ShowVisualOverlay(note)
    if not note then return end
    overlayV = overlayV or buildVisualOverlay()
    overlayV.noteId = note.id
    overlayV.wanted = true
    overlayV.res = nil
    ns.RefreshVisualOverlay(false)
    if ns.UpdateOverlayVisibility then ns.UpdateOverlayVisibility() end
end

function ns.HideVisualOverlay()
    if overlayV then overlayV.wanted = false overlayV:Hide() end
end

function ns.ResetVisualOverlay()
    if not overlayV then return end
    overlayV:SetWidth(DEF_VW)
    overlayV:ClearAllPoints()
    overlayV:SetPoint("CENTER", UIParent, "CENTER", -360, 80)
    ns.RefreshVisualOverlay(true)
end

-- ------------------------------------------------------------------ page
local TOOL_OPTS = {
    { key = "select", label = "Move" }, { key = "free", label = "Draw" }, { key = "line", label = "Line" }, { key = "arrow", label = "Arrow" },
    { key = "circle", label = "Circle" }, { key = "box", label = "Box" }, { key = "text", label = "Text" },
}
local ROLES = { "T", "H", "D" }

local function build(page)
    local card = W.Card(page, "Visual notes", PAGE_W, BODY_H)
    card:SetPoint("TOPLEFT", 0, 0)
    vp.card = card
    local IN = PAGE_W - 28

    -- row 1: note chooser, title, actions
    vp.pick = W.Dropdown(card, 170, function()
        local n = current()
        return n and n.title or "No note"
    end, function()
        local items = {}
        for _, n in ipairs(V.List()) do
            items[#items + 1] = { key = n.id, label = n.title, sub = n.from and ("from " .. n.from) or (n.unread and "new" or "") }
        end
        return { items = items, onPick = function(it) selectNote(it.key) end }
    end)
    vp.pick:SetPoint("TOPLEFT", 14, -32)
    vp.title = W.Input(card, 190, false)
    vp.title:SetPoint("LEFT", vp.pick, "RIGHT", 8, 0)
    vp.title.edit:SetScript("OnTextChanged", function(self)
        if loading then return end
        local n = current()
        if n then n.title = (self:GetText() ~= "" and self:GetText() or "Untitled") n.autoTitle = nil vp.pick:Refresh() end
    end)
    local bNew = W.Button(card, "New", 56, newNote, true)
    bNew:SetPoint("LEFT", vp.title, "RIGHT", 8, 0)
    local bDel = W.Button(card, "Delete", 62, function()
        local n = current()
        if not n then return end
        W.Confirm("Delete the visual note \"" .. n.title .. "\"?", function()
            V.Delete(n.id)
            local l = V.List()
            selectNote(l[1] and l[1].id or nil)
        end)
    end)
    bDel:SetPoint("LEFT", bNew, "RIGHT", 6, 0)
    local bShare = W.Button(card, "Export", 64, function()
        local n = current()
        if n then W.TextDialog("Share string (copy this)", V.ToShareString(n)) end
    end)
    bShare:SetPoint("LEFT", bDel, "RIGHT", 6, 0)
    local bImp = W.Button(card, "Import", 64, function()
        W.TextDialog("Paste a visual note string", "", function(text, dlg)
            local data, err = V.FromShareString(text)
            if not data then dlg.status:SetText(err or "Could not read that.") return end
            local n = V.Add({ title = data.title, map = data.map, items = data.items })
            dlg:Hide()
            selectNote(n.id)
        end)
    end)
    bImp:SetPoint("LEFT", bShare, "RIGHT", 6, 0)

    -- row 2: map, floor, undo etc.
    vp.mapDD = W.Dropdown(card, 150, function()
        local n = current()
        return n and M.NameOf(n.map) or "Map"
    end, function()
        M.Scan(function() end)
        return { filter = function(text) return M.PickerItems(text) end, onPick = function(it) setMap(it.key) end }
    end)
    vp.mapDD:SetPoint("TOPLEFT", 14, -66)
    vp.bossDD = W.Dropdown(card, 200, function() return "Raid / boss" end, function()
        return { filter = function(text) return M.BossItems(text) end, onPick = function(it)
            local n = current()
            if not n then return end
            n.map = it.key
            local auto = (n.title == "New visual note" or n.title == "Untitled" or n.autoTitle)
            if auto then
                n.title = it.boss and (it.raid.name .. " - " .. it.boss) or it.raid.name
                n.autoTitle = true
            end
            vp.resKey = nil
            ns.RefreshVisual()
        end }
    end)
    vp.bossDD:SetPoint("LEFT", vp.mapDD, "RIGHT", 8, 0)
    vp.floorDD = W.Dropdown(card, 112, function()
        local n = current()
        if not (n and vp.res and vp.res.floors) then return "Floor" end
        for _, f in ipairs(vp.res.floors) do if f.key == n.map then return f.name end end
        return "Floor"
    end, function()
        local items = {}
        for _, f in ipairs(vp.res and vp.res.floors or {}) do items[#items + 1] = { key = f.key, label = f.name } end
        return { items = items, onPick = function(it) setMap(it.key) end }
    end)
    vp.floorDD:SetPoint("LEFT", vp.bossDD, "RIGHT", 8, 0)
    local bClear = W.Button(card, "Clear", 56, function()
        local n = current()
        if not n or #n.items == 0 then return end
        W.Confirm("Remove everything drawn on this note?", function()
            pushUndo() n.items = {} selItem = nil ns.RefreshVisual()
        end)
    end)
    bClear:SetPoint("TOPRIGHT", -14, -66)
    local bDelItem = W.Button(card, "Remove", 66, function()
        local n = current()
        if not (n and selItem and itemStillThere(selItem)) then return end
        pushUndo()
        for i, x in ipairs(n.items) do if x == selItem then table.remove(n.items, i) break end end
        selItem = nil
        render()
    end)
    bDelItem:SetPoint("RIGHT", bClear, "LEFT", -6, 0)
    local bUndo = W.Button(card, "Undo", 56, function()
        local n = current()
        if not n or #undo == 0 then return end
        n.items = table.remove(undo)
        selItem = nil
        render()
    end)
    bUndo:SetPoint("RIGHT", bDelItem, "LEFT", -6, 0)

    -- row 3: tools
    local function refreshTools()
        vp.toolSeg:Refresh()
        for i, b in ipairs(vp.iconBtns) do b:SetSelected(tool.kind == "icon" and tool.id == i) end
        for i, b in ipairs(vp.roleBtns) do b:SetSelected(tool.kind == "role" and tool.id == ROLES[i]) end
    end
    vp.toolSeg = W.Segmented(card, 336, TOOL_OPTS, function() return tool.kind end, function(k)
        tool = { kind = k }
        refreshTools()
    end)
    vp.toolSeg:SetPoint("TOPLEFT", 14, -100)
    vp.iconBtns, vp.roleBtns = {}, {}
    local x0 = 14 + 336 + 8
    for i = 1, 8 do
        local b = W.ToolButton(card, 26, function() tool = { kind = "icon", id = i } refreshTools() end)
        b:SetPoint("TOPLEFT", x0 + (i - 1) * 28, -100)
        b.icon:SetTexture(ICONS_TEX)
        local col, row = (i - 1) % 4, math.floor((i - 1) / 4)
        b.icon:SetTexCoord(col * 0.25, col * 0.25 + 0.25, row * 0.25, row * 0.25 + 0.25)
        b.icon:Show() b.label:Hide()
        vp.iconBtns[i] = b
    end
    local x1 = x0 + 8 * 28 + 8
    for i, r in ipairs(ROLES) do
        local b = W.ToolButton(card, 26, function() tool = { kind = "role", id = r } refreshTools() end)
        b:SetPoint("TOPLEFT", x1 + (i - 1) * 28, -100)
        b.label:SetText(r)
        local c = V.ROLE_COLOR[r]
        b.label:SetTextColor(c[1], c[2], c[3], 1)
        vp.roleBtns[i] = b
    end

    -- row 4: colours and size
    vp.swatches = {}
    for i, col in ipairs(V.PALETTE) do
        local b = CreateFrame("Button", nil, card)
        b:SetSize(17, 17)
        b:SetPoint("TOPLEFT", 14 + ((i - 1) % 12) * 19, -134 - math.floor((i - 1) / 12) * 19)
        b.border = W.Rect(b, "BACKGROUND", { 0.2, 0.22, 0.26, 1 })
        b.border:SetAllPoints()
        b.fill = b:CreateTexture(nil, "ARTWORK")
        b.fill:SetPoint("TOPLEFT", 1, -1)
        b.fill:SetPoint("BOTTOMRIGHT", -1, 1)
        b.fill:SetColorTexture(col[1], col[2], col[3], 1)
        b:SetScript("OnClick", function()
            colorIdx = i
            ns.RefreshVisual(true)
            applyToSelected("color", i)
        end)
        vp.swatches[i] = b
    end
    vp.size = W.Slider(card, "Size", 190, 20, 100, 2, function() return sizeVal end, function(v)
        sizeVal = v
        applyToSelected("size", v)
    end)
    vp.size:SetPoint("TOPLEFT", 14 + 12 * 19 + 24, -126)
    vp.helpTxt = W.Text(card, 10, C.dim)
    vp.helpTxt:SetPoint("TOPLEFT", 14 + 12 * 19 + 24 + 202, -130)
    vp.helpTxt:SetWidth(IN - (12 * 19 + 24 + 202))
    vp.helpTxt:SetJustifyV("TOP")
    vp.helpTxt:SetText("Right-click an item to remove it. Pick a colour or size while an item is selected to change it.")

    -- canvas
    vp.holder = W.Box(card, { 0.03, 0.035, 0.045, 1 }, C.border)
    vp.holder:SetSize(MAX_CW, MAX_CH)
    vp.holder:SetPoint("TOPLEFT", 14, -180)
    cv = CreateFrame("Button", nil, vp.holder)
    cv:SetPoint("TOPLEFT", 1, -1)
    cv:SetSize(MAX_CW - 2, MAX_CH - 2)
    cv:RegisterForClicks("LeftButtonDown", "LeftButtonUp", "RightButtonDown")
    cv:SetScript("OnMouseDown", onMouseDown)
    cv:SetScript("OnMouseUp", function(_, button) if button == "LeftButton" then endDrag() end end)
    cv:SetScript("OnHide", endDrag)
    vp.cv = cv
    mainCtx = { cv = cv, pools = {}, w = vp.w, h = vp.h }
    vp.mapNote = W.Text(vp.holder, 11, C.warn, "OUTLINE")
    vp.mapNote:SetPoint("TOPLEFT", 8, -8)
    vp.mapNote:SetPoint("TOPRIGHT", -8, -8)
    vp.mapNote:SetJustifyH("LEFT")
    vp.hint = W.Text(vp.holder, 13, C.dim)
    vp.hint:SetPoint("CENTER", 0, 0)
    vp.hint:SetText("Click New to start a visual note, or Import one.")

    -- bottom: send
    vp.send = W.Button(card, "Send note", 110, function()
        local n = current()
        if n then ns.SendVisual(n, db().sendChannel or "GROUP", db().sendTarget) end
    end, true)
    vp.send:SetPoint("BOTTOMLEFT", 14, 14)
    vp.channel = W.ChannelPicker(card, 350)
    vp.channel:SetPoint("LEFT", vp.send, "RIGHT", 10, 0)
    vp.pin = W.InlineToggle(card, "Show on screen", 190,
        function() return overlayV and overlayV.wanted and overlayV.noteId == sel and true or false end,
        function(v)
            if v then
                local n = current()
                if n then ns.ShowVisualOverlay(n) end
            else
                ns.HideVisualOverlay()
            end
        end)
    vp.pin:SetPoint("BOTTOMRIGHT", -14, 14)
    vp.from = W.Text(vp.holder, 11, C.text, "OUTLINE")
    vp.from:SetPoint("BOTTOMRIGHT", -6, 6)
    vp.from:SetJustifyH("RIGHT")
    refreshTools()
end

function ns.RefreshVisual(light)
    if not cv then return end
    local l = V.List()
    if not current() then sel = l[1] and l[1].id or nil selItem = nil end
    local n = current()
    local r, g, b = W.Accent()
    for i, sw in ipairs(vp.swatches) do
        if i == colorIdx then sw.border:SetColorTexture(r, g, b, 1) else sw.border:SetColorTexture(0.2, 0.22, 0.26, 1) end
    end
    if light then render() return end
    if not M.cache then
        M.Scan(function()
            vp.resKey = nil
            if ns.IsUIShown() and ns.CurrentPage() == "visual" then ns.RefreshVisual() end
        end)
    end
    if n and vp.resKey ~= (n.id .. "|" .. n.map) then
        vp.res = M.Resolve(n.map)
        vp.resKey = n.id .. "|" .. n.map
    elseif not n then
        vp.res = nil
    end
    local aspect = (vp.res and vp.res.aspect) or 1.6
    local w, h = MAX_CW - 2, (MAX_CW - 2) / aspect
    if h > MAX_CH - 2 then h = MAX_CH - 2 w = h * aspect end
    vp.w, vp.h = w, h
    vp.holder:SetSize(w + 2, h + 2)
    vp.holder:ClearAllPoints()
    vp.holder:SetPoint("TOPLEFT", vp.card, "TOPLEFT", 14 + math.floor((MAX_CW - w - 2) / 2), -180)
    cv:SetSize(w, h)
    loading = true
    vp.title.edit:SetText(n and n.title or "")
    loading = false
    vp.pick:Refresh()
    vp.mapDD:Refresh()
    vp.floorDD:Refresh()
    if vp.res and vp.res.floors then vp.floorDD:Show() else vp.floorDD:Hide() end
    vp.size:Refresh()
    vp.channel:Refresh()
    vp.from:SetText(n and n.from and ("Received from " .. n.from) or "")
    vp.pin:Refresh()
    if vp.res and vp.res.missing then
        vp.mapNote:SetText((M.cache and "The game has no map art for " or "Looking up the map for ") .. (vp.res.name or "this raid")
            .. (M.cache and " yet, so this is a blank grid. Add your own image (see README)." or "..."))
    else
        vp.mapNote:SetText("")
    end
    render()
end

ns.RegisterPage({ key = "visual", label = "Visual notes", title = "Visual notes", sub = "Draw on a raid map and share the picture with your group.", order = 40,
    build = build, refresh = function() ns.RefreshVisual() end })
