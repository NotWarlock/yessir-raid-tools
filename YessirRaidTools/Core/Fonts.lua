-- Fonts.lua: lets the player choose the font of the whole addon (Settings > Appearance).
-- Sources: the fonts every client ships, a few bundled in Media\Fonts, fonts registered with LibSharedMedia by other
-- addons, and a custom file path. Every font string made through the widget kit is re-fonted live.
local addonName, ns = ...
local W = ns.W

local F = {}
ns.Fonts = F

local DEFAULT_PATH = W.FONT
local DEFAULT_HEAD = W.HEAD_FONT
local MEDIA = "Interface\\AddOns\\" .. addonName .. "\\Media\\Fonts\\"

local BUILTIN = {
    { key = "default",   label = "Friz Quadrata (game default)", path = DEFAULT_PATH },
    { key = "arial",     label = "Arial Narrow",                  path = "Fonts\\ARIALN.TTF" },
    { key = "skurri",    label = "Skurri",                        path = "Fonts\\skurri.ttf" },
    { key = "morpheus",  label = "Morpheus (fancy)",              path = "Fonts\\MORPHEUS.TTF" },
    { key = "liberation", label = "Liberation Sans (clean)",      path = MEDIA .. "LiberationSans-Regular.ttf" },
    { key = "poppins",   label = "Poppins (rounded)",             path = MEDIA .. "Poppins-Regular.ttf" },
    { key = "dejavumono", label = "DejaVu Sans Mono (monospace)", path = MEDIA .. "DejaVuSansMono.ttf" },
}

local function db() return ns.db or {} end

local function lsm()
    if not LibStub then return nil end
    local ok, lib = pcall(LibStub, "LibSharedMedia-3.0", true)
    return ok and lib or nil
end

-- All choices: { key, label, path }
function F.List()
    local out = {}
    for _, f in ipairs(BUILTIN) do out[#out + 1] = f end
    local l = lsm()
    if l and l.List then
        local ok, names = pcall(l.List, l, "font")
        if ok and type(names) == "table" then
            table.sort(names)
            for _, n in ipairs(names) do
                local ok2, path = pcall(l.Fetch, l, "font", n)
                if ok2 and type(path) == "string" then out[#out + 1] = { key = "lsm:" .. n, label = n .. " (shared media)", path = path } end
            end
        end
    end
    return out
end

-- does the client accept this font file? (SetFont reports failure for a missing or invalid file)
local probe
local function usable(path)
    if type(path) ~= "string" or path == "" then return false end
    if not probe then probe = UIParent:CreateFontString(nil, "OVERLAY") end
    local ok, res = pcall(probe.SetFont, probe, path, 12, "")
    return ok and res ~= false
end

function F.CustomPath() return string.gsub(db().uiFontPath or "", "^%s*(.-)%s*$", "%1") end

function F.Key() return db().uiFont or "default" end

function F.Label()
    if F.CustomPath() ~= "" then return "Custom file" end
    local k = F.Key()
    for _, f in ipairs(F.List()) do if f.key == k then return f.label end end
    return BUILTIN[1].label
end

-- The font path in use now.
function F.Path()
    local custom = F.CustomPath()
    if custom ~= "" then return custom end
    local k = F.Key()
    for _, f in ipairs(F.List()) do if f.key == k then return f.path end end
    return DEFAULT_PATH
end

function F.TitlesToo() return db().uiFontTitles == true end

-- Apply the chosen font to everything made so far, and to everything made from now on.
function F.Apply(noRefresh)
    local path = F.Path()
    if path ~= DEFAULT_PATH and not usable(path) then
        ns.Print("Font not found or not usable: " .. tostring(path) .. ". Using the game font instead.")
        path = DEFAULT_PATH
    end
    W.FONT = path
    W.HEAD_FONT = F.TitlesToo() and path or DEFAULT_HEAD
    for fs, t in pairs(W.tracked) do
        local f = t.head and W.HEAD_FONT or W.FONT
        local ok, res = pcall(fs.SetFont, fs, f, t.size, t.flags)
        if not ok or res == false then pcall(fs.SetFont, fs, DEFAULT_PATH, t.size, t.flags) end
    end
    if not noRefresh and ns.RefreshUI then pcall(ns.RefreshUI) end
end

function F.Pick(key)
    if not ns.db then return end
    ns.db.uiFont = key
    ns.db.uiFontPath = ""
    F.Apply()
end

function F.SetCustom(path)
    if not ns.db then return end
    ns.db.uiFontPath = path or ""
    F.Apply()
end

function F.SetTitlesToo(v)
    if not ns.db then return end
    ns.db.uiFontTitles = v and true or false
    F.Apply()
end
