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
    { key = "atkinson", label = "Atkinson Hyperlegible Next (easy to read)", path = MEDIA .. "AtkinsonHyperlegibleNext-400.ttf" },
    { key = "robotocond", label = "Roboto Condensed (narrow)", path = MEDIA .. "RobotoCondensed-400.ttf" },
    { key = "barlowsemi", label = "Barlow Semi Condensed", path = MEDIA .. "BarlowSemiCondensed-400.ttf" },
    { key = "lexend", label = "Lexend (wide and clear)", path = MEDIA .. "Lexend-400.ttf" },
    { key = "titillium", label = "Titillium Web", path = MEDIA .. "TitilliumWeb-400.ttf" },
    { key = "russo", label = "Russo One (bold, sci-fi)", path = MEDIA .. "RussoOne-400.ttf" },
    { key = "cinzel", label = "Cinzel (fantasy serif)", path = MEDIA .. "Cinzel-400.ttf" },
    { key = "firamono", label = "Fira Mono (monospace)", path = MEDIA .. "FiraMono-400.ttf" },
    { key = "inter", label = "Inter (modern UI)", path = MEDIA .. "Inter-Medium.ttf" },
    { key = "firasans", label = "Fira Sans", path = MEDIA .. "FiraSans-Medium.ttf" },
    { key = "firacond", label = "Fira Sans Condensed (narrow)", path = MEDIA .. "FiraSansCondensed-Medium.ttf" },
    { key = "ptsansnarrow", label = "PT Sans Narrow", path = MEDIA .. "PTSansNarrow-Regular.ttf" },
}

local function db() return ns.db or {} end

local function lsm()
    if not LibStub then return nil end
    local ok, lib = pcall(LibStub, "LibSharedMedia-3.0", true)
    return ok and lib or nil
end

-- Fonts made for Chinese, Korean, Japanese or Cyrillic text are left out of the list (names and paths are checked).
local NON_ENGLISH = { "arhei", "arkai", "bhei0", "bkai0", "blei0", "2002", "cyr", "chinese", "korean", "japanese", "hangul",
    "cjk", "k_damage", "k_pagetext", "hanyi", "simsun", "simhei", "mingliu", "malgun", "noto sans sc", "noto sans tc",
    "noto sans jp", "noto sans kr", "_cn", "_kr", "_tw", "_ru" }
local function nonEnglish(label, path)
    local hay = string.lower((label or "") .. " " .. (path or ""))
    for _, tok in ipairs(NON_ENGLISH) do
        if string.find(hay, tok, 1, true) then return true end
    end
    return false
end

-- Every font this addon knows of, working or not: { key, label, path }
local function listAll()
    local out = {}
    for _, f in ipairs(BUILTIN) do out[#out + 1] = f end
    local l = lsm()
    if l and l.List then
        local ok, names = pcall(l.List, l, "font")
        if ok and type(names) == "table" then
            table.sort(names)
            for _, n in ipairs(names) do
                local ok2, path = pcall(l.Fetch, l, "font", n)
                if ok2 and type(path) == "string" and not nonEnglish(n, path) then out[#out + 1] = { key = "lsm:" .. n, label = n .. " (shared media)", path = path } end
            end
        end
    end
    return out
end

-- Shared-media fonts that this client refuses are checked in the background (F.Scan) and left out of the list, so the
-- picker only offers fonts that work. The font in use is always listed.
local verified = {}   -- [path] = true when it loaded, false when it never did
function F.List()
    local out = {}
    local cur = F.Key and F.Key() or "default"
    for _, f in ipairs(listAll()) do
        if string.sub(f.key, 1, 4) ~= "lsm:" or verified[f.path] == true or f.key == cur then out[#out + 1] = f end
    end
    return out
end

-- does the client accept this font file? SetFont's own answer is not trusted on its own (some clients answer false for a
-- font that did load), so the font the string reports afterwards counts too.
local probe
local lastWhy = ""
local function same(a, b) return type(a) == "string" and type(b) == "string" and string.lower((string.gsub(a, "/", "\\"))) == string.lower((string.gsub(b, "/", "\\"))) end
local useNilFlags = false
local function applyTo(fs, path, size, flags)
    local ok, res
    if useNilFlags then ok, res = pcall(fs.SetFont, fs, path, size) else ok, res = pcall(fs.SetFont, fs, path, size, flags or "") end
    local got = fs.GetFont and select(1, fs:GetFont()) or nil
    lastWhy = "SetFont " .. (ok and ("returned " .. tostring(res)) or ("errored: " .. tostring(res))) .. ", the string then reports " .. tostring(got)
    if not ok then return false end
    if res == false then return same(got, path) end
    return true
end
local function tryPath(path)
    if not probe then probe = UIParent:CreateFontString(nil, "OVERLAY", "GameFontNormal") end
    if applyTo(probe, path, 12, "") then return true end
    for fs, t in pairs(W.tracked) do   -- a text already on screen, restored afterwards
        local was, wsize, wflags = fs:GetFont()
        local ok = applyTo(fs, path, t.size, t.flags)
        if was then pcall(fs.SetFont, fs, was, wsize or t.size, wflags or t.flags or "") end
        return ok
    end
    return false
end

-- returns ok, the spelling of the path that worked. Some clients only take one spelling of a path or no flags argument, so
-- those are tried too.
local function usable(path)
    if type(path) ~= "string" or path == "" then return false end
    local fwd = string.gsub(path, "\\", "/")
    local tried = {}
    for _, v in ipairs({ { path, false }, { fwd, false }, { path, true }, { fwd, true } }) do
        useNilFlags = v[2]
        if tryPath(v[1]) then return true, v[1] end
        tried[#tried + 1] = (v[2] and "no flags " or "") .. (v[1] == path and "backslash" or "slash") .. ": " .. lastWhy
    end
    useNilFlags = false
    lastWhy = table.concat(tried, " | ")
    return false
end

function F.CustomPath() return string.gsub(db().uiFontPath or "", "^%s*(.-)%s*$", "%1") end

function F.Key() return db().uiFont or "default" end

function F.Label()
    if F.CustomPath() ~= "" then return "Custom file" end
    local k = F.Key()
    for _, f in ipairs(listAll()) do if f.key == k then return f.label end end
    return BUILTIN[1].label
end

-- The font path in use now.
function F.Path()
    local custom = F.CustomPath()
    if custom ~= "" then return custom end
    local k = F.Key()
    for _, f in ipairs(listAll()) do if f.key == k then return f.path end end
    return DEFAULT_PATH
end

function F.TitlesToo() return db().uiFontTitles == true end

-- Apply the chosen font to everything made so far, and to everything made from now on.
local applyToken = 0
function F.Apply(noRefresh, attempt, token)
    if not attempt then applyToken = applyToken + 1 token = applyToken end
    if token ~= applyToken then return end   -- a newer pick replaced this one
    attempt = attempt or 0
    local path = F.Path()
    local okFont, used = true, path
    if path ~= DEFAULT_PATH then okFont, used = usable(path) end
    if okFont then
        path = used
    elseif attempt < 8 and C_Timer and C_Timer.After then
        -- a font file from an addon folder can answer "false" the first time while the client is still loading it, and
        -- accept it a moment later. Wait and ask again before giving up; the text keeps its current font meanwhile.
        C_Timer.After(0.6, function() F.Apply(noRefresh, attempt + 1, token) end)
        return
    else
        ns.Print("Font not found or not usable: " .. tostring(path) .. " (" .. lastWhy .. "). Using the game font instead and resetting the choice.")
        if ns.db then ns.db.uiFont = "default" ns.db.uiFontPath = "" end   -- so it does not complain on every start
        path = DEFAULT_PATH
    end
    W.FONT = path
    W.HEAD_FONT = F.TitlesToo() and path or DEFAULT_HEAD
    for fs, t in pairs(W.tracked) do
        local f = t.head and W.HEAD_FONT or W.FONT
        if not applyTo(fs, f, t.size, t.flags) then pcall(fs.SetFont, fs, DEFAULT_PATH, t.size, t.flags) end
    end
    if not noRefresh and ns.RefreshUI then pcall(ns.RefreshUI) end
end

-- Background check of the shared-media fonts: a few per tick, each retried several times because the client loads font
-- files in the background and answers "false" until it has.
local scanning = false
function F.Scan()
    if scanning or not (C_Timer and C_Timer.After) then return end
    local todo, tries = {}, {}
    for _, f in ipairs(listAll()) do
        if string.sub(f.key, 1, 4) == "lsm:" and verified[f.path] == nil then todo[#todo + 1] = f.path end
    end
    if #todo == 0 then return end
    scanning = true
    if not probe then probe = UIParent:CreateFontString(nil, "OVERLAY", "GameFontNormal") end
    local function step()
        local path = table.remove(todo, 1)
        if not path then scanning = false return end
        useNilFlags = false
        local ok = applyTo(probe, path, 12, "") or applyTo(probe, (string.gsub(path, "\\", "/")), 12, "")
        if ok then
            verified[path] = true
        else
            tries[path] = (tries[path] or 0) + 1
            if tries[path] >= 6 then verified[path] = false else todo[#todo + 1] = path end
        end
        C_Timer.After(0.15, step)
    end
    C_Timer.After(0.15, step)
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
