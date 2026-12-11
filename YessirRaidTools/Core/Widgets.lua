-- Widgets.lua: a small flat, dark widget toolkit (panels, buttons, switches, slider, swatches,
-- scrolling text box). Everything is drawn from plain colour textures, so it does not depend on
-- Blizzard templates. The accent colour is user selectable and re-applied live.
local addonName, ns = ...

local W = {}
ns.W = W

W.FONT = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
W.WHITE = "Interface\\Buttons\\WHITE8X8"
-- Display font for the logo and page titles (every client ships it; falls back to the normal font).
W.HEAD_FONT = "Fonts\\MORPHEUS.TTF"

W.C = {
    bg     = { 0.076, 0.057, 0.046, 0.97 },
    side   = { 0.048, 0.035, 0.028, 1.00 },
    card   = { 0.112, 0.088, 0.073, 1.00 },
    input  = { 0.056, 0.042, 0.034, 1.00 },
    border = { 0.255, 0.205, 0.172, 1.00 },
    text   = { 0.92, 0.87, 0.82, 1 },
    dim    = { 0.64, 0.57, 0.52, 1 },
    good   = { 0.42, 0.78, 0.48, 1 },
    warn   = { 1.00, 0.75, 0.20, 1 },
    bad    = { 0.95, 0.36, 0.30, 1 },
    off    = { 0.58, 0.54, 0.50, 1 },
}
local C = W.C

W.ACCENTS = {
    { key = "rust",   name = "Rust",   r = 0.80, g = 0.48, b = 0.31 },
    { key = "pine",   name = "Pine",   r = 0.50, g = 0.62, b = 0.43 },
    { key = "snow",   name = "Snow",   r = 0.82, g = 0.78, b = 0.75 },
    { key = "brass",  name = "Brass",  r = 0.89, g = 0.65, b = 0.24 },
    { key = "ember",  name = "Ember",  r = 0.96, g = 0.42, b = 0.22 },
    { key = "teal",   name = "Verdigris", r = 0.07, g = 0.84, b = 0.69 },
    { key = "violet", name = "Violet", r = 0.62, g = 0.45, b = 1.00 },
    { key = "rose",   name = "Rose",   r = 1.00, g = 0.36, b = 0.50 },
    { key = "class",  name = "Class" },
}

function W.AccentColor(key)
    if key == "class" then
        local _, file = UnitClass("player")
        local c = RAID_CLASS_COLORS and file and RAID_CLASS_COLORS[file]
        if c then return c.r, c.g, c.b end
    end
    for _, a in ipairs(W.ACCENTS) do
        if a.key == key and a.r then return a.r, a.g, a.b end
    end
    return 0.80, 0.48, 0.31
end

function W.Accent()
    return W.AccentColor(ns.db and ns.db.accent or "rust")
end

local accentUsers = {}
function W.OnAccent(fn)
    accentUsers[#accentUsers + 1] = fn
    fn()
end
function W.RefreshAccent()
    for _, fn in ipairs(accentUsers) do fn() end
end

-- ------------------------------------------------------------------ primitives
function W.Box(parent, bg, border, name)
    local f = CreateFrame("Frame", name, parent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    if f.SetBackdrop then
        f:SetBackdrop({ bgFile = W.WHITE, edgeFile = W.WHITE, edgeSize = 1 })
        f:SetBackdropColor(bg[1], bg[2], bg[3], bg[4] or 1)
        f:SetBackdropBorderColor(border[1], border[2], border[3], border[4] or 1)
    end
    return f
end

function W.Rect(parent, layer, color)
    local t = parent:CreateTexture(nil, layer or "ARTWORK")
    t:SetColorTexture(color[1], color[2], color[3], color[4] or 1)
    return t
end

-- every font string and edit box made here is remembered (weakly), so the font can be changed live (Core\\Fonts.lua)
local tracked = setmetatable({}, { __mode = "k" })
W.tracked = tracked

function W.Text(parent, size, color, flags)
    local fs = parent:CreateFontString(nil, "OVERLAY")
    fs:SetFont(W.FONT, size or 12, flags or "")
    tracked[fs] = { size = size or 12, flags = flags or "" }
    local c = color or C.text
    fs:SetTextColor(c[1], c[2], c[3], c[4] or 1)
    fs:SetJustifyH("LEFT")
    return fs
end

-- Display-font text (logo, page titles). Falls back to the normal font if the display font is missing.
function W.Heading(parent, size, color, flags)
    local fs = W.Text(parent, size, color, flags)
    if W.HEAD_FONT then pcall(fs.SetFont, fs, W.HEAD_FONT, size or 16, flags or "") end
    tracked[fs].head = true
    return fs
end

local function paintBox(f, bg, border)
    if f.SetBackdropColor then
        f:SetBackdropColor(bg[1], bg[2], bg[3], bg[4] or 1)
        f:SetBackdropBorderColor(border[1], border[2], border[3], border[4] or 1)
    end
end

-- ------------------------------------------------------------------ card
-- A titled panel. Returns the card; content goes below card.body_top (y offset -34).
function W.Card(parent, title, width, height)
    local card = W.Box(parent, C.card, C.border)
    card:SetSize(width, height)
    -- a short accent tab on the top edge and a hairline under the title
    card.tab = card:CreateTexture(nil, "OVERLAY")
    card.tab:SetPoint("TOPLEFT", 0, 0)
    card.tab:SetSize(34, 2)
    card.rule = card:CreateTexture(nil, "ARTWORK")
    card.rule:SetPoint("TOPLEFT", 14, -29)
    card.rule:SetPoint("TOPRIGHT", -14, -29)
    card.rule:SetHeight(1)
    card.rule:SetColorTexture(C.border[1], C.border[2], C.border[3], 0.9)
    card.title = W.Text(card, 11, C.dim, "")
    card.title:SetPoint("TOPLEFT", 14, -11)
    card.title:SetText(string.upper(title or ""))
    W.OnAccent(function()
        local r, g, b = W.Accent()
        card.tab:SetColorTexture(r, g, b, 1)
        card.title:SetTextColor(r * 0.55 + 0.42, g * 0.55 + 0.42, b * 0.55 + 0.42, 1)
    end)
    return card
end

-- ------------------------------------------------------------------ button
function W.Button(parent, label, width, onClick, primary)
    local b = CreateFrame("Button", nil, parent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    b:SetSize(width or 100, 26)
    if b.SetBackdrop then b:SetBackdrop({ bgFile = W.WHITE, edgeFile = W.WHITE, edgeSize = 1 }) end
    b.text = W.Text(b, 12, C.text)
    b.text:SetPoint("CENTER", 0, 0)
    b.text:SetText(label)
    if not primary then                                   -- outlined buttons get an accent underline on hover
        b.hasUnder = true
        b.under = b:CreateTexture(nil, "OVERLAY")
        b.under:SetPoint("BOTTOMLEFT", 1, 1)
        b.under:SetPoint("BOTTOMRIGHT", -1, 1)
        b.under:SetHeight(2)
        b.under:Hide()
    end
    local hover = false
    local function paint()
        local r, g, bl = W.Accent()
        if primary then
            paintBox(b, { r, g, bl, hover and 1 or 0.88 }, { r, g, bl, 1 })
            b.text:SetTextColor(0.03, 0.04, 0.05, 1)
        elseif b.active then                                  -- switched-on state, for toggle-style buttons
            paintBox(b, { r, g, bl, hover and 0.30 or 0.20 }, { r, g, bl, 0.9 })
            b.text:SetTextColor(r, g, bl, 1)
        elseif hover then
            paintBox(b, { r, g, bl, 0.14 }, { r, g, bl, 0.9 })
            b.text:SetTextColor(r, g, bl, 1)
        else
            paintBox(b, { 0.062, 0.051, 0.045, 1 }, C.border)
            b.text:SetTextColor(C.text[1], C.text[2], C.text[3], 1)
        end
        if b.hasUnder == true then
            b.under:SetColorTexture(r, g, bl, 1)
            if hover or b.active then b.under:Show() else b.under:Hide() end
        end
    end
    b:SetScript("OnEnter", function() hover = true paint() end)
    b:SetScript("OnLeave", function() hover = false paint() end)
    b:SetScript("OnClick", function(...) if onClick then onClick(...) end end)
    function b:SetLabel(t) self.text:SetText(t) end
    function b:SetActive(v) self.active = v and true or false paint() end
    W.OnAccent(paint)
    return b
end

-- ------------------------------------------------------------------ sidebar navigation item
function W.NavButton(parent, label, width, onClick)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(width, 34)
    b.bg = W.Rect(b, "BACKGROUND", { 1, 1, 1, 0 })
    b.bg:SetAllPoints()
    b.bar = b:CreateTexture(nil, "ARTWORK")
    b.bar:SetPoint("TOPLEFT", 0, 0)
    b.bar:SetPoint("BOTTOMLEFT", 0, 0)
    b.bar:SetWidth(2)
    b.text = W.Text(b, 13, C.dim)
    b.text:SetPoint("LEFT", 18, 0)
    b.text:SetText(label)
    b.active, b.hover = false, false
    local function paint()
        local r, g, bl = W.Accent()
        b.bar:SetColorTexture(r, g, bl, b.active and 1 or 0)
        if b.active then
            b.bg:SetColorTexture(r, g, bl, 0.09)
            b.text:SetTextColor(r * 0.35 + 0.65, g * 0.35 + 0.65, bl * 0.35 + 0.65, 1)
        elseif b.hover then
            b.bg:SetColorTexture(1, 1, 1, 0.04)
            b.text:SetTextColor(C.text[1], C.text[2], C.text[3], 1)
        else
            b.bg:SetColorTexture(1, 1, 1, 0)
            b.text:SetTextColor(C.dim[1], C.dim[2], C.dim[3], 1)
        end
    end
    function b:SetActive(v) self.active = v and true or false paint() end
    b:SetScript("OnEnter", function() b.hover = true paint() end)
    b:SetScript("OnLeave", function() b.hover = false paint() end)
    b:SetScript("OnClick", function() if onClick then onClick() end end)
    W.OnAccent(paint)
    return b
end

-- A small group heading for the sidebar ("PLANNING", "RAID DAY", ...).
function W.NavHeading(parent, label, width)
    local h = CreateFrame("Frame", nil, parent)
    h:SetSize(width, 18)
    h.text = W.Text(h, 9, C.dim)
    h.text:SetPoint("LEFT", 18, -2)
    h.text:SetText(string.upper(label))
    h.line = W.Rect(h, "ARTWORK", { C.border[1], C.border[2], C.border[3], 0.8 })
    h.line:SetPoint("LEFT", h.text, "RIGHT", 6, 0)
    h.line:SetPoint("RIGHT", -12, 0)
    h.line:SetHeight(1)
    return h
end

-- ------------------------------------------------------------------ switch row
-- get() -> boolean, set(boolean). Returns the row; row:Refresh() repaints from get().
function W.Toggle(parent, label, desc, width, get, set)
    local row = CreateFrame("Frame", nil, parent)
    row:SetSize(width, 38)
    row.label = W.Text(row, 12, C.text)
    row.label:SetPoint("TOPLEFT", 0, -2)
    row.label:SetText(label)
    row.desc = W.Text(row, 10, C.dim)
    row.desc:SetPoint("TOPLEFT", 0, -19)
    row.desc:SetWidth(width - 60)
    row.desc:SetText(desc or "")

    local sw = CreateFrame("Button", nil, row)
    sw:SetSize(36, 18)
    sw:SetPoint("RIGHT", 0, 0)
    -- a square slot with an ON / OFF word, instead of a sliding pill
    sw.outline = W.Rect(sw, "BACKGROUND", C.border)
    sw.outline:SetAllPoints()
    sw.track = sw:CreateTexture(nil, "ARTWORK")
    sw.track:SetPoint("TOPLEFT", 1, -1)
    sw.track:SetPoint("BOTTOMRIGHT", -1, 1)
    sw.word = W.Text(sw, 10, C.dim, "")
    sw.word:SetPoint("CENTER", 0, 0)
    sw.word:SetJustifyH("CENTER")
    sw.knob = sw:CreateTexture(nil, "OVERLAY")
    sw.knob:SetSize(1, 1)
    sw.knob:Hide()

    function row:Refresh()
        local on = get() and true or false
        local r, g, b = W.Accent()
        self.on = on
        if on then
            sw.track:SetColorTexture(r, g, b, 0.95)
            sw.word:SetText("ON")
            sw.word:SetTextColor(0.06, 0.045, 0.03, 1)
        else
            sw.track:SetColorTexture(0.06, 0.05, 0.045, 1)
            sw.word:SetText("OFF")
            sw.word:SetTextColor(C.dim[1], C.dim[2], C.dim[3], 1)
        end
    end
    sw:SetScript("OnClick", function()
        set(not get())
        row:Refresh()
    end)
    row.switch = sw
    W.OnAccent(function() row:Refresh() end)
    return row
end

-- A switch with its label on the same line, to the left of it. For tight spots such as a footer.
function W.InlineToggle(parent, label, width, get, set)
    local row = W.Toggle(parent, label, "", width, get, set)
    row:SetHeight(26)
    row.desc:Hide()
    row.label:ClearAllPoints()
    row.label:SetPoint("RIGHT", row.switch, "LEFT", -10, 0)
    row.label:SetJustifyH("RIGHT")
    return row
end

-- ------------------------------------------------------------------ slider
function W.Slider(parent, label, width, minV, maxV, step, get, set, fmt)
    local row = CreateFrame("Frame", nil, parent)
    row:SetSize(width, 40)
    row.label = W.Text(row, 12, C.text)
    row.label:SetPoint("TOPLEFT", 0, -2)
    row.label:SetText(label)
    row.value = W.Text(row, 12, C.dim)
    row.value:SetPoint("TOPRIGHT", 0, -2)
    row.value:SetJustifyH("RIGHT")

    local trackW = width
    local s = CreateFrame("Slider", nil, row)
    s:SetPoint("TOPLEFT", 0, -22)
    s:SetSize(trackW, 14)
    s:SetOrientation("HORIZONTAL")
    s:SetMinMaxValues(minV, maxV)
    s:SetValueStep(step)
    if s.SetObeyStepOnDrag then s:SetObeyStepOnDrag(true) end
    s.rail = W.Rect(s, "BACKGROUND", { 0.12, 0.13, 0.15, 1 })
    s.rail:SetPoint("LEFT", 0, 0)
    s.rail:SetPoint("RIGHT", 0, 0)
    s.rail:SetHeight(4)
    s.fill = s:CreateTexture(nil, "ARTWORK")
    s.fill:SetPoint("LEFT", 0, 0)
    s.fill:SetHeight(4)
    local thumb = s:CreateTexture(nil, "OVERLAY")
    thumb:SetSize(10, 14)
    s:SetThumbTexture(thumb)
    s.thumb = thumb

    local function show(v)
        row.value:SetText(fmt and fmt(v) or tostring(v))
        local frac = (maxV > minV) and ((v - minV) / (maxV - minV)) or 0
        s.fill:SetWidth(math.max(1, trackW * frac))
    end
    function row:Refresh()
        local r, g, b = W.Accent()
        s.fill:SetColorTexture(r, g, b, 1)
        thumb:SetColorTexture(r, g, b, 1)
        local v = get()
        self.programmatic = true
        s:SetValue(v)
        self.programmatic = false
        show(v)
    end
    s:SetScript("OnValueChanged", function(_, v)
        if row.programmatic then return end
        v = math.floor(v / step + 0.5) * step
        show(v)
        set(v)
    end)
    W.OnAccent(function() row:Refresh() end)
    row.slider = s
    return row
end

-- ------------------------------------------------------------------ accent swatches
function W.Swatches(parent, width, get, set)
    local row = CreateFrame("Frame", nil, parent)
    row:SetSize(width, 44)
    row.label = W.Text(row, 12, C.text)
    row.label:SetPoint("TOPLEFT", 0, -2)
    row.label:SetText("Accent colour")
    row.buttons = {}
    for i, a in ipairs(W.ACCENTS) do
        local b = CreateFrame("Button", nil, row)
        b:SetSize(24, 18)
        b:SetPoint("TOPLEFT", (i - 1) * 30, -22)
        b.edge = W.Rect(b, "BACKGROUND", C.border)
        b.edge:SetAllPoints()
        b.fill = b:CreateTexture(nil, "ARTWORK")
        b.fill:SetPoint("TOPLEFT", 2, -2)
        b.fill:SetPoint("BOTTOMRIGHT", -2, 2)
        b.key = a.key
        b:SetScript("OnClick", function()
            set(a.key)
            W.RefreshAccent()
        end)
        row.buttons[i] = b
    end
    row.name = W.Text(row, 11, C.dim)
    row.name:SetPoint("TOPLEFT", #W.ACCENTS * 30 + 6, -25)
    function row:Refresh()
        local cur = get()
        for _, b in ipairs(self.buttons) do
            local r, g, bl = W.AccentColor(b.key)
            b.fill:SetColorTexture(r, g, bl, 1)
            if b.key == cur then b.edge:SetColorTexture(1, 1, 1, 1) else b.edge:SetColorTexture(C.border[1], C.border[2], C.border[3], 1) end
        end
        for _, a in ipairs(W.ACCENTS) do
            if a.key == cur then self.name:SetText(a.name) end
        end
    end
    W.OnAccent(function() row:Refresh() end)
    return row
end

-- ------------------------------------------------------------------ single line input
function W.Input(parent, width, numeric)
    local box = W.Box(parent, C.input, C.border)
    box:SetSize(width, 26)
    local eb = CreateFrame("EditBox", nil, box)
    eb:SetPoint("TOPLEFT", 8, -2)
    eb:SetPoint("BOTTOMRIGHT", -8, 2)
    eb:SetFont(W.FONT, 12, "")
    tracked[eb] = { size = 12, flags = "" }
    eb:SetTextColor(C.text[1], C.text[2], C.text[3], 1)
    eb:SetAutoFocus(false)
    if numeric then eb:SetNumeric(true) end
    eb:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    eb:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    eb:SetScript("OnEditFocusGained", function()
        local r, g, b = W.Accent()
        if box.SetBackdropBorderColor then box:SetBackdropBorderColor(r, g, b, 1) end
    end)
    eb:SetScript("OnEditFocusLost", function()
        if box.SetBackdropBorderColor then box:SetBackdropBorderColor(C.border[1], C.border[2], C.border[3], 1) end
    end)
    box.edit = eb
    return box
end

-- ------------------------------------------------------------------ scrolling multi-line text box
function W.ScrollEdit(parent, width, height)
    local box = W.Box(parent, C.input, C.border)
    box:SetSize(width, height)
    local scroll = CreateFrame("ScrollFrame", nil, box)
    scroll:SetPoint("TOPLEFT", 8, -8)
    scroll:SetPoint("BOTTOMRIGHT", -18, 8)
    local eb = CreateFrame("EditBox", nil, scroll)
    eb:SetMultiLine(true)
    eb:SetAutoFocus(false)
    eb:SetFont(W.FONT, 12, "")
    tracked[eb] = { size = 12, flags = "" }
    eb:SetTextColor(C.text[1], C.text[2], C.text[3], 1)
    eb:SetWidth(width - 36)
    eb:SetHeight(height)
    eb:SetMaxLetters(200000)
    eb:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    scroll:SetScrollChild(eb)

    local bar = CreateFrame("Slider", nil, box)
    bar:SetPoint("TOPRIGHT", -5, -8)
    bar:SetPoint("BOTTOMRIGHT", -5, 8)
    bar:SetWidth(6)
    bar:SetOrientation("VERTICAL")
    bar:SetMinMaxValues(0, 1)
    bar:SetValue(0)
    bar.rail = W.Rect(bar, "BACKGROUND", { 0.10, 0.11, 0.13, 1 })
    bar.rail:SetAllPoints()
    local thumb = bar:CreateTexture(nil, "OVERLAY")
    thumb:SetSize(6, 36)
    bar:SetThumbTexture(thumb)
    W.OnAccent(function()
        local r, g, b = W.Accent()
        thumb:SetColorTexture(r, g, b, 0.85)
    end)
    scroll:SetScript("OnScrollRangeChanged", function(_, _, yrange)
        bar:SetMinMaxValues(0, math.max(tonumber(yrange) or 0, 0))
    end)
    bar:SetScript("OnValueChanged", function(_, v) scroll:SetVerticalScroll(v) end)
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", function(_, delta)
        local lo, hi = bar:GetMinMaxValues()
        local v = math.min(math.max((bar:GetValue() or 0) - delta * 40, lo), hi)
        bar:SetValue(v)
    end)
    box:SetScript("OnMouseDown", function() eb:SetFocus() end)
    box.edit, box.scroll, box.bar = eb, scroll, bar
    return box
end

-- ====================================================================== additional widgets

local function newBackdropButton(parent, size_w, size_h)
    local b = CreateFrame("Button", nil, parent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    b:SetSize(size_w, size_h)
    if b.SetBackdrop then b:SetBackdrop({ bgFile = W.WHITE, edgeFile = W.WHITE, edgeSize = 1 }) end
    return b
end

-- ------------------------------------------------------------------ segmented control
function W.Segmented(parent, width, options, get, set)
    local row = CreateFrame("Frame", nil, parent)
    row:SetSize(width, 26)
    local bw = math.floor(width / #options)
    row.buttons = {}
    for i, o in ipairs(options) do
        local b = newBackdropButton(row, bw, 26)
        b:SetPoint("TOPLEFT", (i - 1) * bw, 0)
        b.text = W.Text(b, 11, C.dim)
        b.text:SetPoint("CENTER", 0, 0)
        b.text:SetText(o.label)
        b.key = o.key
        b:SetScript("OnClick", function()
            set(o.key)
            row:Refresh()
        end)
        row.buttons[i] = b
    end
    function row:Refresh()
        local cur = get()
        local r, g, bl = W.Accent()
        for _, b in ipairs(self.buttons) do
            if b.key == cur then
                paintBox(b, { r, g, bl, 0.18 }, { r, g, bl, 0.9 })
                b.text:SetTextColor(C.text[1], C.text[2], C.text[3], 1)
            else
                paintBox(b, { 0.105, 0.115, 0.135, 1 }, C.border)
                b.text:SetTextColor(C.dim[1], C.dim[2], C.dim[3], 1)
            end
        end
    end
    W.OnAccent(function() row:Refresh() end)
    return row
end

-- ------------------------------------------------------------------ scrolling container
-- Returns a holder; put children in holder.content and call holder:SetContentHeight(h).
function W.ScrollArea(parent, width, height)
    local holder = CreateFrame("Frame", nil, parent)
    holder:SetSize(width, height)
    local scroll = CreateFrame("ScrollFrame", nil, holder)
    scroll:SetPoint("TOPLEFT", 0, 0)
    scroll:SetPoint("BOTTOMRIGHT", -12, 0)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(width - 12, height)
    scroll:SetScrollChild(content)

    local bar = CreateFrame("Slider", nil, holder)
    bar:SetPoint("TOPRIGHT", 0, 0)
    bar:SetPoint("BOTTOMRIGHT", 0, 0)
    bar:SetWidth(6)
    bar:SetOrientation("VERTICAL")
    bar:SetMinMaxValues(0, 1)
    bar:SetValue(0)
    bar.rail = W.Rect(bar, "BACKGROUND", { 0.10, 0.11, 0.13, 1 })
    bar.rail:SetAllPoints()
    local thumb = bar:CreateTexture(nil, "OVERLAY")
    thumb:SetSize(6, 40)
    bar:SetThumbTexture(thumb)
    W.OnAccent(function()
        local r, g, b = W.Accent()
        thumb:SetColorTexture(r, g, b, 0.85)
    end)
    bar:SetScript("OnValueChanged", function(_, v) scroll:SetVerticalScroll(v) end)
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", function(_, delta)
        local lo, hi = bar:GetMinMaxValues()
        local v = math.min(math.max((bar:GetValue() or 0) - delta * 40, lo), hi)
        bar:SetValue(v)
    end)
    function holder:SetContentHeight(h)
        content:SetHeight(h)
        local range = math.max(0, h - height)
        bar:SetMinMaxValues(0, range)
        if range == 0 then bar:Hide() else bar:Show() end
    end
    holder.content, holder.scroll, holder.bar = content, scroll, bar
    return holder
end

-- ------------------------------------------------------------------ list picker (with optional search)
local PICK_ROWS = 12
local picker

local function buildPicker()
    local p = W.Box(UIParent, C.card, C.border, "YessirRaidToolsPicker")
    p:SetFrameStrata("FULLSCREEN_DIALOG")
    p:SetSize(316, 60)
    p:Hide()
    p.catcher = CreateFrame("Button", nil, UIParent)
    p.catcher:SetAllPoints(UIParent)
    p.catcher:SetFrameStrata("FULLSCREEN")
    p.catcher:Hide()
    p.catcher:SetScript("OnClick", function() p:Hide() end)
    p:SetScript("OnHide", function() p.catcher:Hide() end)
    p.search = W.Input(p, 300, false)
    p.search:SetPoint("TOPLEFT", 8, -8)
    p.rows = {}
    for i = 1, PICK_ROWS do
        local b = CreateFrame("Button", nil, p)
        b:SetSize(300, 24)
        b.bg = W.Rect(b, "BACKGROUND", { 1, 1, 1, 0 })
        b.bg:SetAllPoints()
        b.text = W.Text(b, 12, C.text)
        b.text:SetPoint("LEFT", 8, 0)
        b.text:SetWidth(190)
        b.sub = W.Text(b, 10, C.dim)
        b.sub:SetPoint("RIGHT", -8, 0)
        b.sub:SetJustifyH("RIGHT")
        b:SetScript("OnEnter", function() b.bg:SetColorTexture(1, 1, 1, 0.07) end)
        b:SetScript("OnLeave", function() b.bg:SetColorTexture(1, 1, 1, 0) end)
        b:SetScript("OnClick", function()
            local it = p.view[i + p.offset]
            p:Hide()
            if it and p.onPick then p.onPick(it) end
        end)
        p.rows[i] = b
    end
    p.count = W.Text(p, 10, C.dim)
    p.count:SetPoint("BOTTOMRIGHT", -10, 6)
    p.count:SetJustifyH("RIGHT")
    function p:Render()
        for i = 1, PICK_ROWS do
            local it = self.view[i + self.offset]
            local row = self.rows[i]
            if it then
                row.text:SetText(it.label or "")
                row.sub:SetText(it.sub or "")
                row:Show()
            else
                row:Hide()
            end
        end
        self.count:SetText(#self.view > PICK_ROWS and (#self.view .. " entries, scroll for more") or "")
    end
    p:EnableMouseWheel(true)
    p:SetScript("OnMouseWheel", function(_, delta)
        p.offset = math.max(0, math.min(p.offset - delta * 3, math.max(0, #p.view - PICK_ROWS)))
        p:Render()
    end)
    p.search.edit:SetScript("OnTextChanged", function(self)
        if not p.filterFn then return end
        p.view = p.filterFn(self:GetText()) or {}
        p.offset = 0
        p:Render()
    end)
    return p
end

-- opts: items (array of {key,label,sub}), filter(text) -> items (optional, enables search), onPick(item)
function W.OpenPicker(anchor, opts)
    picker = picker or buildPicker()
    local p = picker
    p.onPick, p.filterFn, p.offset = opts.onPick, opts.filter, 0
    p.view = opts.items or (opts.filter and opts.filter("")) or {}
    local top = 8
    if opts.filter then
        p.search:Show()
        p.search.edit:SetText("")
        top = 40
    else
        p.search:Hide()
    end
    for i, row in ipairs(p.rows) do
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", 8, -top - (i - 1) * 24)
    end
    -- size to the list: a short list gets a short menu, a search list stays full height
    local n = #p.view
    local rowsShown = opts.filter and PICK_ROWS or math.min(n, PICK_ROWS)
    local more = n > PICK_ROWS or opts.filter
    p:SetHeight(top + rowsShown * 24 + (more and 22 or 8))
    local hasSub = false
    for _, it in ipairs(p.view) do if it.sub and it.sub ~= "" then hasSub = true break end end
    local width = 316
    if not opts.filter and not hasSub then
        local okw, aw = pcall(function() return anchor:GetWidth() end)
        width = math.max((okw and type(aw) == "number") and aw or 160, 160)
    end
    p:SetWidth(width)
    for _, row in ipairs(p.rows) do
        row:SetWidth(width - 16)
        row.text:SetWidth(hasSub and 190 or (width - 32))
    end
    local ok, s = pcall(function() return anchor:GetEffectiveScale() / UIParent:GetEffectiveScale() end)
    p:SetScale((ok and type(s) == "number" and s > 0) and s or 1)
    p:ClearAllPoints()
    p:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -2)
    p:Render()
    p.catcher:Show()
    p:Show()
end

-- A flat button that opens a picker. optsFn() returns the opts for W.OpenPicker.
function W.Dropdown(parent, width, getLabel, optsFn)
    local b = W.Button(parent, "", width, nil)
    b.text:ClearAllPoints()
    b.text:SetPoint("LEFT", 10, 0)
    b.text:SetPoint("RIGHT", -22, 0)
    b.text:SetJustifyH("LEFT")
    b.arrow = W.Text(b, 10, C.dim)
    b.arrow:SetPoint("RIGHT", -8, 0)
    b.arrow:SetText("v")
    b:SetScript("OnClick", function() W.OpenPicker(b, optsFn()) end)
    function b:Refresh() self.text:SetText(getLabel() or "") end
    b:Refresh()
    return b
end

-- ------------------------------------------------------------------ modal dialogs
local function newModal(name, w, h)
    local f = W.Box(UIParent, C.bg, C.border, name)
    f:SetSize(w, h)
    f:SetPoint("CENTER")
    f:SetFrameStrata("FULLSCREEN_DIALOG")
    f:EnableMouse(true)
    f:Hide()
    f.catcher = CreateFrame("Button", nil, UIParent)
    f.catcher:SetAllPoints(UIParent)
    f.catcher:SetFrameStrata("FULLSCREEN")
    f.catcher:Hide()
    f.catcher.bg = W.Rect(f.catcher, "BACKGROUND", { 0, 0, 0, 0.45 })
    f.catcher.bg:SetAllPoints()
    f:SetScript("OnShow", function() f.catcher:Show() end)
    f:SetScript("OnHide", function() f.catcher:Hide() end)
    f.title = W.Text(f, 14, C.text)
    f.title:SetPoint("TOPLEFT", 16, -14)
    local top = f:CreateTexture(nil, "OVERLAY")
    top:SetPoint("TOPLEFT", 1, -1)
    top:SetPoint("TOPRIGHT", -1, -1)
    top:SetHeight(2)
    W.OnAccent(function() local r, g, b = W.Accent() top:SetColorTexture(r, g, b, 1) end)
    return f
end
W.Modal = newModal

local prompt
function W.Prompt(title, default, onOk)
    if not prompt then
        prompt = newModal("YessirRaidToolsPrompt", 360, 130)
        prompt.input = W.Input(prompt, 328, false)
        prompt.input:SetPoint("TOPLEFT", 16, -44)
        prompt.ok = W.Button(prompt, "OK", 90, function()
            local text = prompt.input.edit:GetText()
            prompt:Hide()
            if prompt.onOk then prompt.onOk(text) end
        end, true)
        prompt.ok:SetPoint("BOTTOMRIGHT", -16, 14)
        prompt.cancel = W.Button(prompt, "Cancel", 90, function() prompt:Hide() end)
        prompt.cancel:SetPoint("RIGHT", prompt.ok, "LEFT", -8, 0)
        prompt.input.edit:SetScript("OnEnterPressed", function() prompt.ok:GetScript("OnClick")() end)
        prompt.input.edit:SetScript("OnEscapePressed", function() prompt:Hide() end)
    end
    prompt.title:SetText(title or "")
    prompt.onOk = onOk
    prompt.input.edit:SetText(default or "")
    prompt:Show()
    prompt.input.edit:SetFocus()
    return prompt
end

local confirm
function W.Confirm(text, onYes)
    if not confirm then
        confirm = newModal("YessirRaidToolsConfirm", 360, 120)
        confirm.msg = W.Text(confirm, 12, C.text)
        confirm.msg:SetPoint("TOPLEFT", 16, -44)
        confirm.msg:SetWidth(328)
        confirm.yes = W.Button(confirm, "Yes", 90, function()
            confirm:Hide()
            if confirm.onYes then confirm.onYes() end
        end, true)
        confirm.yes:SetPoint("BOTTOMRIGHT", -16, 14)
        confirm.no = W.Button(confirm, "No", 90, function() confirm:Hide() end)
        confirm.no:SetPoint("RIGHT", confirm.yes, "LEFT", -8, 0)
    end
    confirm.title:SetText("Are you sure?")
    confirm.msg:SetText(text or "")
    confirm.onYes = onYes
    confirm:Show()
end

local textDialog
function W.TextDialog(title, text, onImport)
    if not textDialog then
        textDialog = newModal("YessirRaidToolsTextDialog", 560, 330)
        textDialog.box = W.ScrollEdit(textDialog, 528, 210)
        textDialog.box:SetPoint("TOPLEFT", 16, -44)
        textDialog.status = W.Text(textDialog, 11, C.dim)
        textDialog.status:SetPoint("BOTTOMLEFT", 16, 20)
        textDialog.close = W.Button(textDialog, "Close", 90, function() textDialog:Hide() end)
        textDialog.close:SetPoint("BOTTOMRIGHT", -16, 14)
        textDialog.import = W.Button(textDialog, "Import", 90, function()
            if textDialog.onImport then textDialog.onImport(textDialog.box.edit:GetText(), textDialog) end
        end, true)
        textDialog.import:SetPoint("RIGHT", textDialog.close, "LEFT", -8, 0)
    end
    textDialog.title:SetText(title or "")
    textDialog.onImport = onImport
    textDialog.status:SetText("")
    textDialog.box.edit:SetText(text or "")
    if onImport then textDialog.import:Show() else textDialog.import:Hide() end
    textDialog:Show()
    textDialog.box.edit:SetFocus()
    if text and text ~= "" then textDialog.box.edit:HighlightText() end
    return textDialog
end

-- ------------------------------------------------------------------ small square tool button
function W.ToolButton(parent, size, onClick)
    local b = newBackdropButton(parent, size, size)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetPoint("CENTER", 0, 0)
    b.icon:SetSize(size - 8, size - 8)
    b.icon:Hide()
    b.label = W.Text(b, 11, C.text)
    b.label:SetPoint("CENTER", 0, 0)
    b.selected, b.hover = false, false
    local function paint()
        local r, g, bl = W.Accent()
        if b.selected then paintBox(b, { r, g, bl, 0.22 }, { r, g, bl, 1 })
        elseif b.hover then paintBox(b, { 0.13, 0.14, 0.16, 1 }, { r, g, bl, 0.6 })
        else paintBox(b, { 0.105, 0.115, 0.135, 1 }, C.border) end
    end
    function b:SetSelected(v) self.selected = v and true or false paint() end
    b:SetScript("OnEnter", function() b.hover = true paint() end)
    b:SetScript("OnLeave", function() b.hover = false paint() end)
    b:SetScript("OnClick", function(...) if onClick then onClick(...) end end)
    W.OnAccent(paint)
    return b
end

-- ------------------------------------------------------------------ send-channel chooser
-- Stores the choice in ns.db.sendChannel (GROUP / GUILD / WHISPER) and ns.db.sendTarget.
function W.ChannelPicker(parent, width)
    local row = CreateFrame("Frame", nil, parent)
    row:SetSize(width, 26)
    row.seg = W.Segmented(row, 168, {
        { key = "GROUP", label = "Group" }, { key = "GUILD", label = "Guild" }, { key = "WHISPER", label = "Whisper" },
    }, function() return ns.db and ns.db.sendChannel or "GROUP" end,
       function(k) if ns.db then ns.db.sendChannel = k end row:Refresh() end)
    row.seg:SetPoint("TOPLEFT", 0, 0)
    row.name = W.Input(row, width - 176, false)
    row.name:SetPoint("TOPLEFT", 176, 0)
    row.name.edit:SetScript("OnTextChanged", function(self)
        if ns.db then ns.db.sendTarget = self:GetText() end
    end)
    function row:Refresh()
        self.seg:Refresh()
        local whisper = (ns.db and ns.db.sendChannel) == "WHISPER"
        if whisper then self.name:Show() else self.name:Hide() end
        if ns.db and self.name.edit:GetText() ~= (ns.db.sendTarget or "") then self.name.edit:SetText(ns.db.sendTarget or "") end
    end
    return row
end
