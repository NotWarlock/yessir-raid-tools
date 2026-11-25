-- PageNotes.lua: the "Notes" page (write, save, send and receive text notes) and the on-screen overlay.
local addonName, ns = ...
local W = ns.W
local C = W.C
local PAGE_W, BODY_H = ns.PAGE_W, ns.BODY_H
local N = ns.Notes

local nt = { rows = {}, offset = 0 }
ns.ui.notes = nt
local sel, loading, mode = nil, false, "edit"
local ROWS = 14
local LIST_W = 220

local function db() return ns.db or {} end

local function current() return sel and N.Get(sel) or nil end

local function select(id)
    sel = id
    local n = current()
    if n then n.unread = nil end
    ns.RefreshNotes()
end

-- ------------------------------------------------------------------ overlay (pinned note)
-- A movable, resizable window showing one note. Look and visibility come from the Settings page.
local overlay
local inCombat = false
local STRATA = { "BACKGROUND", "LOW", "MEDIUM", "HIGH", "DIALOG" }
local DEF_W, DEF_H = 340, 170

ns.overlayFrames = ns.overlayFrames or {}

-- Look shared by every pinned window (text note and visual note): alpha, scale, strata, background,
-- border (fades out together with the background), lock.
function ns.ApplyOverlayLook(f)
    local d = db()
    local bg = (d.noteBgAlpha or 92) / 100
    f:SetAlpha((d.noteAlpha or 100) / 100)
    f:SetScale((d.noteScale or 100) / 100)
    f:SetFrameStrata(d.noteStrata or "BACKGROUND")
    f.bgTex:SetColorTexture(0.076, 0.057, 0.046, bg)
    if f.SetBackdropBorderColor then f:SetBackdropBorderColor(C.border[1], C.border[2], C.border[3], bg) end
    if f.bar then f.bar:SetAlpha(bg) end
    local locked = d[f.lockKey or "noteLocked"] and true or false
    if f.lockBtn then f.lockBtn.text:SetText(locked and "Locked" or "Lock") f.lockBtn.text:SetTextColor(locked and C.warn[1] or C.dim[1], locked and C.warn[2] or C.dim[2], locked and C.warn[3] or C.dim[3], 1) end
    f:SetMovable(not locked)
    if f.grip then if locked then f.grip:Hide() else f.grip:Show() end end
end

-- Small Lock / Locked switch on a pinned window, so it can be locked in place without opening the menu.
function ns.AddLockButton(f, rightOffset, topOffset, key)
    f.lockKey = key or "noteLocked"
    local b = CreateFrame("Button", nil, f)
    b:SetSize(44, 18)
    b:SetPoint("TOPRIGHT", -(rightOffset or 28), topOffset or -4)
    b:SetFrameLevel(f:GetFrameLevel() + 10)
    b.text = W.Text(b, 10, C.dim)
    b.text:SetPoint("CENTER", 0, 0)
    b.text:SetText("Lock")
    b:SetScript("OnEnter", function() b.text:SetTextColor(C.text[1], C.text[2], C.text[3], 1) end)
    b:SetScript("OnLeave", function() ns.ApplyOverlayLook(f) end)
    b:SetScript("OnClick", function()
        if not ns.db then return end
        ns.db[f.lockKey] = not ns.db[f.lockKey]
        if ns.RefreshOverlay then ns.RefreshOverlay() end
        if ns.RefreshPinToggles then ns.RefreshPinToggles() end
    end)
    f.lockBtn = b
    return b
end

local function applyLook()
    if not overlay then return end
    local d = db()
    ns.ApplyOverlayLook(overlay)
    overlay.body:SetFont(W.FONT, d.noteFontSize or 14, d.noteOutline and "OUTLINE" or "")
    overlay.body:SetJustifyH(d.noteAlign or "LEFT")
end

local function buildOverlay()
    local f = W.Box(UIParent, { 0, 0, 0, 0 }, C.border, "YessirRaidToolsNote")
    f.bgTex = W.Rect(f, "BACKGROUND", { 0.076, 0.057, 0.046, 0.92 })
    f.bgTex:SetPoint("TOPLEFT", 1, -1)
    f.bgTex:SetPoint("BOTTOMRIGHT", -1, 1)
    f:SetSize(db().noteW or DEF_W, db().noteH or DEF_H)
    f:SetFrameStrata("BACKGROUND")
    f:SetMovable(true)
    f:SetResizable(true)
    if f.SetResizeBounds then f:SetResizeBounds(160, 70, 1000, 900)
    elseif f.SetMinResize then f:SetMinResize(160, 70) end
    f:EnableMouse(true)
    f:SetClampedToScreen(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function() if not db().noteLocked then f:StartMoving() end end)
    f:SetScript("OnDragStop", function()
        f:StopMovingOrSizing()
        local point, _, relPoint, x, y = f:GetPoint()
        if ns.db and type(x) == "number" then ns.db.overlay = { point = point, relPoint = relPoint, x = x, y = y } end
    end)
    local pos = db().overlay
    f:ClearAllPoints()
    if pos and pos.point then f:SetPoint(pos.point, UIParent, pos.relPoint or pos.point, pos.x or 0, pos.y or 0)
    else f:SetPoint("CENTER", UIParent, "CENTER", 360, 80) end
    local bar = f:CreateTexture(nil, "OVERLAY")
    bar:SetPoint("TOPLEFT", 1, -1)
    bar:SetPoint("TOPRIGHT", -1, -1)
    bar:SetHeight(2)
    W.OnAccent(function() local r, g, b = W.Accent() bar:SetColorTexture(r, g, b, 1) end)
    f.bar = bar
    f.title = W.Text(f, 12, C.text)
    f.title:SetPoint("TOPLEFT", 12, -10)
    f.title:SetPoint("TOPRIGHT", -76, -10)
    W.OnAccent(function() local r, g, b = W.Accent() f.title:SetTextColor(r, g, b, 1) end)
    f.body = W.Text(f, 14, C.text)
    f.body:SetPoint("TOPLEFT", 12, -30)
    f.body:SetPoint("BOTTOMRIGHT", -12, 14)
    f.body:SetJustifyV("TOP")
    if f.body.SetWordWrap then f.body:SetWordWrap(true) end
    local close = CreateFrame("Button", nil, f)
    close:SetSize(22, 22)
    close:SetPoint("TOPRIGHT", -4, -4)
    close.text = W.Text(close, 12, C.dim)
    close.text:SetPoint("CENTER", 0, 0)
    close.text:SetText("X")
    close:SetScript("OnEnter", function() close.text:SetTextColor(C.bad[1], C.bad[2], C.bad[3], 1) end)
    close:SetScript("OnLeave", function() close.text:SetTextColor(C.dim[1], C.dim[2], C.dim[3], 1) end)
    close:SetScript("OnClick", function() f.wanted = false f:Hide() ns.RefreshPinToggles() end)
    -- resize grip, bottom right corner
    local grip = CreateFrame("Button", nil, f)
    grip:SetSize(16, 16)
    grip:SetPoint("BOTTOMRIGHT", -1, 1)
    for k = 1, 3 do
        local t = grip:CreateTexture(nil, "OVERLAY")
        t:SetSize(2, 2 + k * 3)
        t:SetPoint("BOTTOMRIGHT", -3 - (3 - k) * 3, 3)
        t:SetColorTexture(C.dim[1], C.dim[2], C.dim[3], 0.8)
    end
    grip:SetScript("OnMouseDown", function() if not db().noteLocked then f:StartSizing("BOTTOMRIGHT") end end)
    grip:SetScript("OnMouseUp", function()
        f:StopMovingOrSizing()
        if ns.db then
            local w, h = f:GetWidth(), f:GetHeight()
            if type(w) == "number" and type(h) == "number" then ns.db.noteW, ns.db.noteH = math.floor(w + 0.5), math.floor(h + 0.5) end
        end
    end)
    f.grip = grip
    ns.AddLockButton(f, 28, -6)
    f:Hide()
    ns.overlayFrames[#ns.overlayFrames + 1] = f
    return f
end

function ns.RefreshOverlay()
    if ns.RefreshVisualOverlay then ns.RefreshVisualOverlay(true) end
    if not overlay then return end
    local n = overlay.noteId and N.Get(overlay.noteId)
    if not n then overlay.wanted = false overlay:Hide() return end
    applyLook()
    overlay.title:SetText(n.title or "")
    overlay.body:SetText(ns.FormatNote(n.text))
end

-- Show or hide the pinned windows according to the visibility rules in Settings.
function ns.UpdateOverlayVisibility()
    local d = db()
    local pass = true
    if d.noteHideSolo and not (IsInGroup and IsInGroup()) then pass = false end
    if pass and d.noteRaidOnly then
        local inInstance, kind = IsInInstance()
        if not (inInstance and kind == "raid") then pass = false end
    end
    if pass and d.noteHideCombat and inCombat then pass = false end
    for _, f in ipairs(ns.overlayFrames) do f:SetShown(f.wanted and pass or false) end
end

function ns.SetCombatState(v)
    inCombat = v and true or false
    ns.UpdateOverlayVisibility()
end

function ns.ShowOverlay(note)
    if not note then return end
    overlay = overlay or buildOverlay()
    overlay.noteId = note.id
    overlay.wanted = true
    ns.RefreshOverlay()
    ns.UpdateOverlayVisibility()
end

function ns.HideOverlay()
    if overlay then overlay.wanted = false overlay:Hide() end
end

function ns.ResetOverlay()
    local d = db()
    d.overlay, d.noteW, d.noteH = nil, nil, nil
    if overlay then
        overlay:SetSize(DEF_W, DEF_H)
        overlay:ClearAllPoints()
        overlay:SetPoint("CENTER", UIParent, "CENTER", 360, 80)
    end
    d.overlayV, d.visW = nil, nil
    if ns.ResetVisualOverlay then ns.ResetVisualOverlay() end
    ns.Print("Pinned note position and size reset.")
end

ns.NOTE_STRATA = STRATA

-- ------------------------------------------------------------------ page
local function build(page)
    -- list
    local list = W.Card(page, "Notes", LIST_W, BODY_H)
    list:SetPoint("TOPLEFT", 0, 0)
    for i = 1, ROWS do
        local b = CreateFrame("Button", nil, list)
        b:SetSize(LIST_W - 2, 32)
        b:SetPoint("TOPLEFT", 1, -32 - (i - 1) * 33)
        b.bg = W.Rect(b, "BACKGROUND", { 1, 1, 1, 0 })
        b.bg:SetAllPoints()
        b.bar = b:CreateTexture(nil, "ARTWORK")
        b.bar:SetPoint("TOPLEFT", 0, 0)
        b.bar:SetPoint("BOTTOMLEFT", 0, 0)
        b.bar:SetWidth(3)
        b.title = W.Text(b, 12, C.text)
        b.title:SetPoint("TOPLEFT", 12, -5)
        b.title:SetWidth(LIST_W - 28)
        b.sub = W.Text(b, 10, C.dim)
        b.sub:SetPoint("TOPLEFT", 12, -19)
        b.sub:SetWidth(LIST_W - 28)
        b:SetScript("OnEnter", function() b.hover = true b.bg:SetColorTexture(1, 1, 1, 0.05) end)
        b:SetScript("OnLeave", function() b.hover = false ns.RefreshNotes() end)
        b:SetScript("OnClick", function() local n = N.List()[i + nt.offset] if n then select(n.id) end end)
        nt.rows[i] = b
    end
    list:EnableMouseWheel(true)
    list:SetScript("OnMouseWheel", function(_, delta)
        nt.offset = math.max(0, math.min(nt.offset - delta, math.max(0, #N.List() - ROWS)))
        ns.RefreshNotes()
    end)
    local new = W.Button(list, "New", 96, function()
        local n = N.Add("New note", "")
        select(n.id)
        nt.title.edit:SetFocus()
    end, true)
    new:SetPoint("BOTTOMLEFT", 10, 12)
    local del = W.Button(list, "Delete", 96, function()
        local n = current()
        if not n then return end
        W.Confirm("Delete the note \"" .. n.title .. "\"?", function()
            N.Delete(n.id)
            sel = nil
            local l = N.List()
            if l[1] then select(l[1].id) else ns.RefreshNotes() end
        end)
    end)
    del:SetPoint("LEFT", new, "RIGHT", 8, 0)

    -- editor
    local EW = PAGE_W - LIST_W - 12
    local inner = EW - 28
    local card = W.Card(page, "Note", EW, BODY_H)
    card:SetPoint("TOPLEFT", LIST_W + 12, 0)
    nt.title = W.Input(card, inner, false)
    nt.title:SetPoint("TOPLEFT", 14, -34)
    nt.title.edit:SetScript("OnTextChanged", function(self)
        if loading or not sel then return end
        N.Update(sel, self:GetText(), nil)
        ns.RefreshNotes(true)
    end)

    nt.mode = W.Segmented(card, 170, { { key = "edit", label = "Edit" }, { key = "preview", label = "Preview" } },
        function() return mode end, function(k) mode = k ns.RefreshNotes() end)
    nt.mode:SetPoint("TOPLEFT", 14, -68)
    -- quick insert bar: raid icons and a player picker (inserts at the cursor)
    local function insert(text)
        if not sel then return end
        if mode ~= "edit" then mode = "edit" ns.RefreshNotes() end
        nt.box.edit:SetFocus()
        nt.box.edit:Insert(text)
    end
    local ICONS = { "star", "circle", "diamond", "triangle", "moon", "square", "cross", "skull" }
    nt.icons = {}
    for i, name in ipairs(ICONS) do
        local b = CreateFrame("Button", nil, card)
        b:SetSize(26, 26)
        b:SetPoint("TOPLEFT", 14 + (i - 1) * 30, -102)
        b.bg = W.Rect(b, "BACKGROUND", { 1, 1, 1, 0.04 })
        b.bg:SetAllPoints()
        b.tex = b:CreateTexture(nil, "ARTWORK")
        b.tex:SetSize(20, 20)
        b.tex:SetPoint("CENTER", 0, 0)
        b.tex:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcon_" .. i)
        b:SetScript("OnEnter", function()
            b.bg:SetColorTexture(1, 1, 1, 0.14)
            if GameTooltip then GameTooltip:SetOwner(b, "ANCHOR_TOP") GameTooltip:SetText("{" .. name .. "}") GameTooltip:Show() end
        end)
        b:SetScript("OnLeave", function() b.bg:SetColorTexture(1, 1, 1, 0.04) if GameTooltip then GameTooltip:Hide() end end)
        b:SetScript("OnClick", function() insert("{" .. name .. "}") end)
        nt.icons[i] = b
    end
    local function playerItems(filter)
        local items = {}
        local f = string.lower(filter or "")
        for _, p in ipairs(ns.NameClasses()) do
            if f == "" or string.find(string.lower(p.display), f, 1, true) then
                local hex = ns.ClassHex and ns.ClassHex(p.class) or "ffffff"
                items[#items + 1] = { key = p.display, label = "|cff" .. hex .. p.display .. "|r", hex = hex }
            end
        end
        table.sort(items, function(a, b) return a.key < b.key end)
        return items
    end
    nt.player = W.Dropdown(card, 170, function() return "Insert player..." end, function()
        return { items = playerItems(""), filter = playerItems, onPick = function(it)
            insert("{c:" .. (it.hex or "ffffff") .. "}" .. it.key .. "{/c}")
        end }
    end)
    nt.player:SetPoint("TOPLEFT", 14 + 8 * 30 + 10, -102)
    nt.help = W.Text(card, 10, C.dim)
    nt.help:SetPoint("TOPLEFT", 14, -134)
    nt.help:SetWidth(inner)
    nt.help:SetText("Click an icon or pick a player to insert it where your cursor is. Other codes: {rt1}-{rt8}  {spell:ID}  {c:ff8800}text{/c}.")

    local BOX_TOP = 152
    local BOX_H = BODY_H - BOX_TOP - 100
    nt.box = W.ScrollEdit(card, inner, BOX_H)
    nt.box:SetPoint("TOPLEFT", 14, -BOX_TOP)
    nt.box.edit:SetScript("OnTextChanged", function(self)
        if loading or not sel then return end
        N.Update(sel, nil, self:GetText())
    end)
    nt.preview = W.Box(card, C.input, C.border)
    nt.preview:SetSize(inner, BOX_H)
    nt.preview:SetPoint("TOPLEFT", 14, -BOX_TOP)
    nt.preview.text = W.Text(nt.preview, math.min(db().noteFontSize or 14, 24), C.text)
    nt.preview.text:SetPoint("TOPLEFT", 10, -10)
    nt.preview.text:SetWidth(inner - 20)
    nt.preview.text:SetJustifyV("TOP")
    if nt.preview.text.SetWordWrap then nt.preview.text:SetWordWrap(true) end
    nt.preview:Hide()

    nt.channel = W.ChannelPicker(card, inner)
    nt.channel:SetPoint("BOTTOMLEFT", 14, 52)
    nt.send = W.Button(card, "Send note", 120, function()
        local n = current()
        if n then ns.SendNote(n, db().sendChannel or "GROUP", db().sendTarget) end
    end, true)
    nt.send:SetPoint("BOTTOMLEFT", 14, 14)
    nt.pin = W.InlineToggle(card, "Show on screen", 200,
        function() return overlay and overlay.wanted and overlay.noteId == sel and true or false end,
        function(v)
            if v then ns.ShowOverlay(current()) else ns.HideOverlay() end
        end)
    nt.pin:SetPoint("BOTTOMRIGHT", -14, 14)
    nt.from = W.Text(card, 11, C.dim)
    nt.from:SetPoint("TOPRIGHT", -14, -12)
    nt.from:SetJustifyH("RIGHT")
end

function ns.RefreshNotes(titleOnly)
    if not nt.title then return end
    local l = N.List()
    if not current() then sel = l[1] and l[1].id or nil end
    local r, g, b = W.Accent()
    for i = 1, ROWS do
        local row, n = nt.rows[i], l[i + nt.offset]
        if n then
            row:Show()
            row.title:SetText(n.title or "")
            local sub = n.from and ("from " .. n.from) or "written by you"
            if n.unread then sub = "|cff40d973new|r  " .. sub end
            row.sub:SetText(sub)
            if n.id == sel then
                row.bg:SetColorTexture(r, g, b, 0.12)
                row.bar:SetColorTexture(r, g, b, 1)
            else
                row.bg:SetColorTexture(1, 1, 1, row.hover and 0.05 or 0)
                row.bar:SetColorTexture(0, 0, 0, 0)
            end
        else
            row:Hide()
        end
    end
    if nt.pin then nt.pin:Refresh() end
    if titleOnly then return end
    local n = current()
    loading = true
    nt.title.edit:SetText(n and n.title or "")
    nt.box.edit:SetText(n and n.text or "")
    loading = false
    nt.mode:Refresh()
    nt.channel:Refresh()
    if mode == "preview" then
        nt.box:Hide()
        nt.preview:Show()
        nt.preview.text:SetFont(W.FONT, math.min(db().noteFontSize or 14, 24), "")
        nt.preview.text:SetText(n and ns.FormatNote(n.text) or "")
    else
        nt.preview:Hide()
        nt.box:Show()
    end
    nt.from:SetText(n and n.from and ("Received from " .. n.from) or "")
    nt.pin:Refresh()
    local showBar = mode == "edit" or mode == "preview"
    nt.player:SetShown(showBar)
end

-- Keep the "Show on screen" switches in step when a pinned window is closed with its X.
function ns.RefreshPinToggles()
    if ns.ui and ns.ui.set and ns.ui.set.pinToggles then
        for _, row in ipairs(ns.ui.set.pinToggles) do row:Refresh() end
    end
    if nt.pin then nt.pin:Refresh() end
    local vp = ns.ui and ns.ui.visual
    if vp and vp.pin then vp.pin:Refresh() end
end

-- A note arrived over addon messages.
function ns.OnNoteReceived(note, tier)
    local rule = ns.NoteRule(tier)
    if rule.open then
        sel = note.id
        ns.ShowUI("notes")
    elseif ns.IsUIShown() and ns.CurrentPage() == "notes" then
        ns.RefreshNotes(true)
    end
    if rule.pin then ns.ShowOverlay(note) end
end

ns.RegisterPage({ key = "notes", label = "Notes", title = "Notes", sub = "Write notes, send them to your group and read the ones you receive.", order = 30,
    build = build, refresh = function() ns.RefreshNotes() end })
