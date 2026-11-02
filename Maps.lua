-- Maps.lua: backgrounds for visual notes.
--   "grid"       a blank dark grid (always available)
--   "here"       the map of the zone or instance you are standing in
--   "ui:<id>"    any map the game client has art for (dungeon and raid maps included)
--   "img:<key>"  an image you add yourself, see ns.MapRegistry below and the README
local addonName, ns = ...

ns.Maps = {}
local M = ns.Maps

-- Your own images: copy a .tga or .blp into the addon's Maps folder and list it here.
-- Example (remove the leading -- to use it):
-- { key = "img:mc_overview", name = "Molten Core overview", path = "Interface\\AddOns\\YessirRaidTools\\Maps\\mc_overview.tga", aspect = 1.5 },
ns.MapRegistry = ns.MapRegistry or {
}

-- ------------------------------------------------------------------ raids and bosses
-- The Forever raids (Barrow Deeps and Hyjal Summit are new; boss lists from the pre-release schedule) and the
-- classic raids whose data is still in the client. The game has one map per raid, not one per boss room, so
-- picking a boss selects its raid's map (found by name in the client) and names the note after the boss.
M.RAIDS = {
    { slug = "barrow-deeps", name = "Barrow Deeps", size = 10, group = "Forever raids", search = { "Barrow Deeps" },
      bosses = { "Chillhowl", "Elder Tangleclaw", "Khalith the Dreadspinner", "Well of Sorrow", "Amethrax",
                 "Del'lynar Songwood", "Ravus and Darlissa", "Sonya Darkhallow" } },
    { slug = "hyjal-summit", name = "Hyjal Summit", size = 20, group = "Forever raids", search = { "Hyjal Summit", "Hyjal" },
      bosses = { "Bandalar", "Ancient of Decay", "Time-Lost Battalion", "Sylvestris Dusksong", "Old Gloomlurker",
                 "Gharalis the Abyssal", "Kathris the Haunted", "Anara Chillwind", "Elder Minderel", "Tracker Stillwind",
                 "Council of Thorns", "Nythus the Dreambound", "The Wild King" } },
    { slug = "onyxias-lair", name = "Onyxia's Lair", size = 40, group = "Forever raids", search = { "Onyxia's Lair", "Onyxia" },
      bosses = { "Onyxia" } },
    { slug = "molten-core", name = "Molten Core", size = 40, group = "Classic raids in the client", search = { "Molten Core" },
      bosses = { "Lucifron", "Magmadar", "Gehennas", "Garr", "Shazzrah", "Baron Geddon", "Sulfuron Harbinger",
                 "Golemagg the Incinerator", "Majordomo Executus", "Ragnaros" } },
    { slug = "blackwing-lair", name = "Blackwing Lair", size = 40, group = "Classic raids in the client", search = { "Blackwing Lair" },
      bosses = { "Razorgore the Untamed", "Vaelastrasz the Corrupt", "Broodlord Lashlayer", "Firemaw", "Ebonroc",
                 "Flamegor", "Chromaggus", "Nefarian" } },
    { slug = "zulgurub", name = "Zul'Gurub", size = 20, group = "Classic raids in the client", search = { "Zul'Gurub" },
      bosses = { "High Priestess Jeklik", "High Priest Venoxis", "High Priestess Mar'li", "Bloodlord Mandokir",
                 "Edge of Madness", "Gahz'ranka", "High Priest Thekal", "High Priestess Arlokk", "Jin'do the Hexxer", "Hakkar" } },
    { slug = "ruins-of-ahnqiraj", name = "Ruins of Ahn'Qiraj", size = 20, group = "Classic raids in the client", search = { "Ruins of Ahn'Qiraj" },
      bosses = { "Kurinnaxx", "General Rajaxx", "Moam", "Buru the Gorger", "Ayamiss the Hunter", "Ossirian the Unscarred" } },
    { slug = "temple-of-ahnqiraj", name = "Temple of Ahn'Qiraj", size = 40, group = "Classic raids in the client", search = { "Temple of Ahn'Qiraj", "Ahn'Qiraj Temple" },
      bosses = { "The Prophet Skeram", "Bug Trio", "Battleguard Sartura", "Fankriss the Unyielding", "Viscidus",
                 "Princess Huhuran", "Twin Emperors", "Ouro", "C'Thun" } },
    { slug = "naxxramas", name = "Naxxramas", size = 40, group = "Classic raids in the client", search = { "Naxxramas" },
      bosses = { "Anub'Rekhan", "Grand Widow Faerlina", "Maexxna", "Noth the Plaguebringer", "Heigan the Unclean", "Loatheb",
                 "Instructor Razuvious", "Gothik the Harvester", "The Four Horsemen", "Patchwerk", "Grobbulus", "Gluth",
                 "Thaddius", "Sapphiron", "Kel'Thuzad" } },
}

function M.RaidBySlug(slug)
    for _, r in ipairs(M.RAIDS) do if r.slug == slug then return r end end
    return nil
end

local function norm(s) return (string.gsub(string.lower(tostring(s or "")), "[\226\128\153']", "")) end

-- Find the client's map for a raid by name. Exact name wins, then a partial match; dungeon-type maps first.
function M.FindRaidMap(raid)
    if not (raid and M.cache) then return nil end
    local best, bestScore
    for _, m in ipairs(M.cache) do
        local nm = norm(m.name)
        for rank, term in ipairs(raid.search) do
            local t = norm(term)
            local score
            if nm == t then score = 300 - rank
            elseif string.find(nm, t, 1, true) then score = 200 - rank end
            if score then
                if m.mapType == 4 then score = score + 50 end
                if not bestScore or score > bestScore then best, bestScore = m.id, score end
            end
        end
    end
    return best
end

-- Picker entries for raids and bosses (search matches raid or boss names).
function M.BossItems(search)
    search = string.lower(search or "")
    local items = {}
    for _, r in ipairs(M.RAIDS) do
        local raidMatch = search == "" or string.find(string.lower(r.name), search, 1, true)
        if raidMatch then
            items[#items + 1] = { key = "raid:" .. r.slug, label = r.name .. " (whole raid)", sub = r.size .. "-man", raid = r }
        end
        for _, b in ipairs(r.bosses) do
            if raidMatch or string.find(string.lower(b), search, 1, true) then
                items[#items + 1] = { key = "raid:" .. r.slug, label = r.name .. " - " .. b, sub = r.group == "Forever raids" and "Forever" or "Classic", raid = r, boss = b }
            end
        end
    end
    return items
end

local function mapInfo(id)
    if C_Map and C_Map.GetMapInfo then return C_Map.GetMapInfo(id) end
    return nil
end

function M.NameOf(key)
    if key == "grid" then return "Blank grid" end
    if key == "here" then return "Current location" end
    local rslug = string.match(key or "", "^raid:([%w%-]+)$")
    if rslug then
        local r = M.RaidBySlug(rslug)
        return r and r.name or "Raid map"
    end
    local id = tonumber(string.match(key or "", "^ui:(%d+)$"))
    if id then
        local info = mapInfo(id)
        return info and info.name or ("Map " .. id)
    end
    for _, e in ipairs(ns.MapRegistry) do
        if e.key == key then return e.name end
    end
    return "Blank grid"
end

-- Tile rectangles (fractions of the whole layer) for a map layer.
function M.TileRects(layer)
    local cols = math.ceil(layer.layerWidth / layer.tileWidth)
    local rows = math.ceil(layer.layerHeight / layer.tileHeight)
    local out = {}
    for r = 0, rows - 1 do
        for c = 0, cols - 1 do
            local x0, y0 = c * layer.tileWidth, r * layer.tileHeight
            local w = math.min(layer.tileWidth, layer.layerWidth - x0)
            local h = math.min(layer.tileHeight, layer.layerHeight - y0)
            out[#out + 1] = {
                idx = r * cols + c + 1,
                x = x0 / layer.layerWidth, y = y0 / layer.layerHeight,
                w = w / layer.layerWidth, h = h / layer.layerHeight,
                u = w / layer.tileWidth, v = h / layer.tileHeight,
            }
        end
    end
    return out, cols, rows
end

-- Describe a map key: { kind = "grid" } | { kind = "image", path, aspect } | { kind = "tiles", textures, rects, aspect, floors }
function M.Resolve(key)
    key = key or "grid"
    if key == "here" then
        local id = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
        key = id and ("ui:" .. id) or "grid"
    end
    for _, e in ipairs(ns.MapRegistry) do
        if e.key == key and e.path then
            return { kind = "image", path = e.path, aspect = e.aspect or 1.5, name = e.name, key = key }
        end
    end
    local rslug = string.match(key, "^raid:([%w%-]+)$")
    if rslug then
        local raid = M.RaidBySlug(rslug)
        local mid = raid and M.FindRaidMap(raid)
        if mid then
            local r = M.Resolve("ui:" .. mid)
            if r.kind == "tiles" or r.kind == "image" then
                r.name, r.key, r.raid = raid.name, key, raid
                return r
            end
        end
        return { kind = "grid", name = raid and raid.name or "Raid", key = key, missing = true, raid = raid }
    end
    local id = tonumber(string.match(key, "^ui:(%d+)$"))
    if id and C_Map and C_Map.GetMapArtLayers and C_Map.GetMapArtLayerTextures then
        local layers = C_Map.GetMapArtLayers(id)
        local layer = layers and layers[1]
        local texs = C_Map.GetMapArtLayerTextures(id, 1)
        if layer and layer.layerWidth and layer.layerWidth > 0 and layer.tileWidth and layer.tileWidth > 0 and texs and #texs > 0 then
            local rects = M.TileRects(layer)
            local floors
            if C_Map.GetMapGroupID and C_Map.GetMapGroupMembersInfo then
                local gid = C_Map.GetMapGroupID(id)
                local members = gid and C_Map.GetMapGroupMembersInfo(gid)
                if members and #members > 1 then
                    floors = {}
                    for _, m in ipairs(members) do floors[#floors + 1] = { key = "ui:" .. m.mapID, name = m.name or ("Floor " .. #floors + 1) } end
                end
            end
            return { kind = "tiles", textures = texs, rects = rects, aspect = layer.layerWidth / layer.layerHeight,
                name = M.NameOf(key), key = key, floors = floors }
        end
    end
    return { kind = "grid", name = "Blank grid", key = "grid" }
end

-- ------------------------------------------------------------------ discovery
M.cache = nil
local TYPE_NAMES = { [0] = "Cosmic", [1] = "World", [2] = "Continent", [3] = "Zone", [4] = "Dungeon", [5] = "Micro", [6] = "Orphan" }

-- Scan the client's map list once (in slices so the game does not hitch).
M.waiters = {}
function M.Scan(done)
    if M.cache then if done then done(M.cache) end return end
    if M.scanning then
        if done then M.waiters[#M.waiters + 1] = done end
        return
    end
    M.scanning = true
    if done then M.waiters[#M.waiters + 1] = done end
    local realDone = function(list)
        M.scanning = false
        local w = M.waiters
        M.waiters = {}
        for _, f in ipairs(w) do pcall(f, list) end
    end
    done = realDone
    if not (C_Map and C_Map.GetMapInfo) then
        M.cache = {}
        if done then done(M.cache) end
        return
    end
    local list, nextId, MAXID = {}, 1, 4000
    local function step()
        local last = math.min(nextId + 399, MAXID)
        for id = nextId, last do
            local info = C_Map.GetMapInfo(id)
            if info and info.name and info.name ~= "" then
                list[#list + 1] = { id = id, name = info.name, mapType = info.mapType }
            end
        end
        nextId = last + 1
        if nextId > MAXID then
            M.cache = list
            if done then done(list) end
        else
            C_Timer.After(0, step)
        end
    end
    step()
end

-- Items for the picker: the fixed entries, your own images, then scanned maps.
-- With no search text only dungeon-type maps are listed (that is where raids live).
function M.PickerItems(search)
    local items = {
        { key = "grid", label = "Blank grid", sub = "always available" },
        { key = "here", label = "Current location", sub = "the map you are standing in" },
    }
    for _, e in ipairs(ns.MapRegistry) do
        items[#items + 1] = { key = e.key, label = e.name, sub = "your image" }
    end
    search = string.lower(search or "")
    for _, m in ipairs(M.cache or {}) do
        local isDungeon = (m.mapType == 4)
        local match = search == "" and isDungeon or (search ~= "" and string.find(string.lower(m.name), search, 1, true))
        if match then
            items[#items + 1] = { key = "ui:" .. m.id, label = m.name, sub = (TYPE_NAMES[m.mapType] or "Map") .. " " .. m.id }
        end
        if #items >= 200 then break end
    end
    return items
end
