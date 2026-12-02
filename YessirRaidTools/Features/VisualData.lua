-- VisualData.lua: the visual note model (no UI): items, (de)serialization and hit testing.
--
-- Coordinates are 0..1000 on both axes of the canvas, so a note looks the same at any size.
-- Item types:
--   f  freehand    c w x1 y1 x2 y2 ... (pts = flat array of 0..1000 numbers, 2..MAX_PTS points)
--   i  raid icon   x y id(1-8) s          r  role chip   x y T|H|D s
--   l  line/arrow  x1 y1 x2 y2 c w a      o  circle      x y rad c w
--   b  box         x1 y1 x2 y2 c w        t  text        x y c s text
--   c = palette index, s = size in 1000-wide units, w = thickness in pixels, a = 1 for an arrowhead
local addonName, ns = ...

local V = {}
ns.V = V

V.MAX_ITEMS = 400
V.MAX_PTS = 60
V.MAX_RAW = 1500      -- points kept while a freehand stroke is being drawn (shortened to MAX_PTS when the stroke ends)

-- Shortens a flat { x1, y1, x2, y2, ... } stroke to at most `maxPts` points while keeping its shape (Ramer-Douglas-Peucker:
-- the points that matter most for the outline stay, the ones on straight stretches go). The first and last point are kept.
function V.Simplify(pts, maxPts)
    local n = math.floor(#pts / 2)
    if n <= maxPts then return pts end
    local function distSq(px, py, ax, ay, bx, by)
        local dx, dy = bx - ax, by - ay
        local len = dx * dx + dy * dy
        if len == 0 then return (px - ax) ^ 2 + (py - ay) ^ 2 end
        local t = math.max(0, math.min(1, ((px - ax) * dx + (py - ay) * dy) / len))
        return (px - (ax + t * dx)) ^ 2 + (py - (ay + t * dy)) ^ 2
    end
    local function run(tol)
        local keep = { [1] = true, [n] = true }
        local stack = { { 1, n } }
        local tolSq = tol * tol
        while #stack > 0 do
            local seg = table.remove(stack)
            local a, b = seg[1], seg[2]
            local far, farI = 0, nil
            for i = a + 1, b - 1 do
                local d = distSq(pts[i * 2 - 1], pts[i * 2], pts[a * 2 - 1], pts[a * 2], pts[b * 2 - 1], pts[b * 2])
                if d > far then far, farI = d, i end
            end
            if farI and far > tolSq then
                keep[farI] = true
                stack[#stack + 1] = { a, farI }
                stack[#stack + 1] = { farI, b }
            end
        end
        local out, count = {}, 0
        for i = 1, n do
            if keep[i] then out[#out + 1], out[#out + 2] = pts[i * 2 - 1], pts[i * 2] count = count + 1 end
        end
        return out, count
    end
    local tol, out, count = 0.6, nil, n
    for _ = 1, 24 do
        out, count = run(tol)
        if count <= maxPts then return out end
        tol = tol * 1.5
    end
    -- still too many (should not happen): fall back to evenly spaced points
    local q = {}
    for i = 0, maxPts - 1 do
        local k = 1 + math.floor(i * (n - 1) / (maxPts - 1) + 0.5)
        q[#q + 1], q[#q + 2] = pts[k * 2 - 1], pts[k * 2]
    end
    return q
end

V.PALETTE = {
    { 0.93, 0.13, 0.15 }, { 1.00, 1.00, 1.00 }, { 0.00, 0.00, 0.00 }, { 0.55, 0.55, 0.55 },
    { 0.55, 0.05, 0.10 }, { 1.00, 0.50, 0.10 }, { 1.00, 0.90, 0.10 }, { 0.10, 0.70, 0.30 },
    { 0.10, 0.80, 0.70 }, { 0.10, 0.60, 0.95 }, { 0.25, 0.30, 0.85 }, { 0.60, 0.30, 0.75 },
    { 1.00, 0.65, 0.78 }, { 0.65, 0.85, 0.40 }, { 0.75, 0.50, 0.40 }, { 1.00, 0.75, 0.10 },
    { 0.93, 0.87, 0.65 }, { 0.60, 0.85, 0.90 }, { 0.45, 0.58, 0.75 }, { 0.78, 0.75, 0.90 },
    { 0.50, 0.40, 0.90 }, { 0.75, 0.20, 0.75 }, { 0.78, 0.78, 0.78 }, { 0.40, 1.00, 0.70 },
}

V.ROLE_COLOR = { T = { 0.25, 0.55, 1.00 }, H = { 0.20, 0.85, 0.40 }, D = { 0.95, 0.35, 0.30 } }

local function clamp(v, lo, hi)
    v = tonumber(v)
    if not v then return nil end
    if v < lo then return lo end
    if v > hi then return hi end
    return v
end

local function rnd(v) return math.floor((tonumber(v) or 0) + 0.5) end

function V.CopyItems(items)
    local out = {}
    for i, it in ipairs(items) do
        local c = {}
        for k, v in pairs(it) do c[k] = v end
        if it.pts then c.pts = {} for k, v in ipairs(it.pts) do c.pts[k] = v end end
        out[i] = c
    end
    return out
end

-- ------------------------------------------------------------------ serialization
local function field(it) return end

function V.SerializeItem(it)
    local t = it.t
    if t == "i" then
        return table.concat({ "i", rnd(it.x), rnd(it.y), rnd(it.id), rnd(it.s) }, ",")
    elseif t == "r" then
        return table.concat({ "r", rnd(it.x), rnd(it.y), it.r, rnd(it.s) }, ",")
    elseif t == "l" then
        return table.concat({ "l", rnd(it.x1), rnd(it.y1), rnd(it.x2), rnd(it.y2), rnd(it.c), rnd(it.w), it.a and it.a ~= 0 and 1 or 0 }, ",")
    elseif t == "o" then
        return table.concat({ "o", rnd(it.x), rnd(it.y), rnd(it.rad), rnd(it.c), rnd(it.w) }, ",")
    elseif t == "b" then
        return table.concat({ "b", rnd(it.x1), rnd(it.y1), rnd(it.x2), rnd(it.y2), rnd(it.c), rnd(it.w) }, ",")
    elseif t == "f" then
        local out = { "f", rnd(it.c), rnd(it.w) }
        for _, v in ipairs(it.pts) do out[#out + 1] = rnd(v) end
        return table.concat(out, ",")
    elseif t == "t" then
        return table.concat({ "t", rnd(it.x), rnd(it.y), rnd(it.c), rnd(it.s), ns.Esc(string.sub(it.text or "", 1, 80)) }, ",")
    end
    return nil
end

function V.SerializeItems(items)
    local out = {}
    for _, it in ipairs(items) do
        local s = V.SerializeItem(it)
        if s then out[#out + 1] = s end
    end
    return table.concat(out, ";")
end

local function parseItem(rec)
    local f = ns.Split(rec, ",")
    local t = f[1]
    local C = function(v) return clamp(v, 0, 1000) end
    if t == "i" and #f >= 5 then
        local x, y, id, s = C(f[2]), C(f[3]), clamp(f[4], 1, 8), clamp(f[5], 6, 200)
        if x and y and id and s then return { t = "i", x = x, y = y, id = id, s = s } end
    elseif t == "r" and #f >= 5 then
        local x, y, s = C(f[2]), C(f[3]), clamp(f[5], 6, 200)
        if x and y and s and V.ROLE_COLOR[f[4]] then return { t = "r", x = x, y = y, r = f[4], s = s } end
    elseif t == "l" and #f >= 8 then
        local x1, y1, x2, y2 = C(f[2]), C(f[3]), C(f[4]), C(f[5])
        local c, w = clamp(f[6], 1, #V.PALETTE), clamp(f[7], 1, 12)
        if x1 and y1 and x2 and y2 and c and w then return { t = "l", x1 = x1, y1 = y1, x2 = x2, y2 = y2, c = c, w = w, a = (tonumber(f[8]) == 1) and 1 or 0 } end
    elseif t == "o" and #f >= 6 then
        local x, y, rad, c, w = C(f[2]), C(f[3]), clamp(f[4], 4, 1000), clamp(f[5], 1, #V.PALETTE), clamp(f[6], 1, 12)
        if x and y and rad and c and w then return { t = "o", x = x, y = y, rad = rad, c = c, w = w } end
    elseif t == "b" and #f >= 7 then
        local x1, y1, x2, y2 = C(f[2]), C(f[3]), C(f[4]), C(f[5])
        local c, w = clamp(f[6], 1, #V.PALETTE), clamp(f[7], 1, 12)
        if x1 and y1 and x2 and y2 and c and w then return { t = "b", x1 = x1, y1 = y1, x2 = x2, y2 = y2, c = c, w = w } end
    elseif t == "f" and #f >= 7 then
        local c, w = clamp(f[2], 1, #V.PALETTE), clamp(f[3], 1, 12)
        local pts = {}
        for k = 4, math.min(#f, 3 + V.MAX_PTS * 2) do
            local v = C(f[k])
            if not v then return nil end
            pts[#pts + 1] = v
        end
        if c and w and #pts >= 4 then
            if #pts % 2 == 1 then pts[#pts] = nil end
            return { t = "f", c = c, w = w, pts = pts }
        end
    elseif t == "t" and #f >= 6 then
        local x, y, c, s = C(f[2]), C(f[3]), clamp(f[4], 1, #V.PALETTE), clamp(f[5], 6, 200)
        if x and y and c and s then return { t = "t", x = x, y = y, c = c, s = s, text = string.sub(ns.Unesc(f[6]), 1, 80) } end
    end
    return nil
end

-- Returns items, number of skipped records.
function V.Deserialize(str)
    local items, skipped = {}, 0
    for rec in string.gmatch(tostring(str or ""), "[^;]+") do
        if #items >= V.MAX_ITEMS then skipped = skipped + 1
        else
            local it = parseItem(rec)
            if it then items[#items + 1] = it else skipped = skipped + 1 end
        end
    end
    return items, skipped
end

-- title ~ map ~ items   (the payload that travels over addon messages)
function V.Pack(note)
    return ns.Esc(note.title) .. "~" .. (note.map or "grid") .. "~" .. V.SerializeItems(note.items)
end

function V.Unpack(payload)
    local title, map, body = string.match(payload or "", "^([^~]*)~([^~]*)~(.*)$")
    if not title then return nil, "not a visual note" end
    local items, skipped = V.Deserialize(body)
    return { title = ns.Unesc(title), map = (map ~= "" and map or "grid"), items = items }, skipped
end

-- A string people can paste anywhere.
function V.ToShareString(note) return "YRTV1~" .. V.Pack(note) end

function V.FromShareString(s)
    s = string.gsub(tostring(s or ""), "%s+", "")
    local body = string.match(s, "^YRTV1~(.*)$")
    if not body then return nil, "That is not a Yessir visual note string (it should start with YRTV1~)." end
    return V.Unpack(body)
end

-- ------------------------------------------------------------------ geometry
function V.TextPx(s, W)
    local px = math.floor((tonumber(s) or 36) * W / 1000 * 0.6 + 0.5)
    if px < 8 then px = 8 elseif px > 40 then px = 40 end
    return px
end

local function segDist(px, py, x1, y1, x2, y2)
    local dx, dy = x2 - x1, y2 - y1
    local len2 = dx * dx + dy * dy
    local t = 0
    if len2 > 0 then
        t = ((px - x1) * dx + (py - y1) * dy) / len2
        if t < 0 then t = 0 elseif t > 1 then t = 1 end
    end
    local cx, cy = x1 + t * dx, y1 + t * dy
    return math.sqrt((px - cx) ^ 2 + (py - cy) ^ 2)
end
V.SegDist = segDist

-- Topmost item under the pixel (px, py) on a W x H canvas, or nil.
function V.HitTest(items, px, py, W, H)
    local sx, sy = W / 1000, H / 1000
    for i = #items, 1, -1 do
        local it = items[i]
        if it.t == "i" or it.t == "r" then
            local half = (it.s or 36) * sx / 2 + 3
            if math.abs(px - it.x * sx) <= half and math.abs(py - it.y * sy) <= half then return i end
        elseif it.t == "l" then
            if segDist(px, py, it.x1 * sx, it.y1 * sy, it.x2 * sx, it.y2 * sy) <= math.max(6, (it.w or 3) / 2 + 4) then return i end
        elseif it.t == "f" then
            local p = it.pts
            for k = 1, #p - 3, 2 do
                if segDist(px, py, p[k] * sx, p[k + 1] * sy, p[k + 2] * sx, p[k + 3] * sy) <= math.max(6, (it.w or 3) / 2 + 4) then return i end
            end
        elseif it.t == "o" then
            local d = math.sqrt((px - it.x * sx) ^ 2 + (py - it.y * sy) ^ 2)
            if math.abs(d - (it.rad or 60) * sx) <= 7 then return i end
        elseif it.t == "b" then
            local x1, x2 = math.min(it.x1, it.x2) * sx, math.max(it.x1, it.x2) * sx
            local y1, y2 = math.min(it.y1, it.y2) * sy, math.max(it.y1, it.y2) * sy
            local near = segDist(px, py, x1, y1, x2, y1) <= 7 or segDist(px, py, x2, y1, x2, y2) <= 7
                or segDist(px, py, x2, y2, x1, y2) <= 7 or segDist(px, py, x1, y2, x1, y1) <= 7
            if near then return i end
        elseif it.t == "t" then
            local fpx = V.TextPx(it.s, W)
            local w, h = math.max(1, #(it.text or "")) * fpx * 0.55, fpx
            if math.abs(px - it.x * sx) <= w / 2 + 3 and math.abs(py - it.y * sy) <= h / 2 + 3 then return i end
        end
    end
    return nil
end

-- Moves an item by (dx, dy) in note units and returns what was really applied. The whole item stops at the
-- edge of the picture together (it used to clamp every point on its own, which squashed strokes into the border).
function V.Move(it, dx, dy)
    local lox, hix, loy, hiy
    local function see(x, y)
        if not lox or x < lox then lox = x end
        if not hix or x > hix then hix = x end
        if not loy or y < loy then loy = y end
        if not hiy or y > hiy then hiy = y end
    end
    if it.pts then
        for k = 1, #it.pts, 2 do see(it.pts[k], it.pts[k + 1]) end
    elseif it.x1 then
        see(it.x1, it.y1) see(it.x2, it.y2)
    else
        see(it.x, it.y)
    end
    if not lox then return 0, 0 end
    dx = math.min(1000 - hix, math.max(-lox, dx))
    dy = math.min(1000 - hiy, math.max(-loy, dy))
    if it.pts then
        for k = 1, #it.pts, 2 do it.pts[k], it.pts[k + 1] = it.pts[k] + dx, it.pts[k + 1] + dy end
    elseif it.x1 then
        it.x1, it.x2, it.y1, it.y2 = it.x1 + dx, it.x2 + dx, it.y1 + dy, it.y2 + dy
    else
        it.x, it.y = it.x + dx, it.y + dy
    end
    return dx, dy
end

-- ------------------------------------------------------------------ saved visual notes
V.MAX_NOTES = 30

function V.List()
    ns.db.visuals = ns.db.visuals or {}
    return ns.db.visuals
end

function V.Get(id)
    for _, n in ipairs(V.List()) do if n.id == id then return n end end
    return nil
end

-- note: { title, map, items, from? }. Newest first; the oldest are dropped past MAX_NOTES.
function V.Add(note)
    local list = V.List()
    note.id = note.id or string.format("%08x", math.random(0, 0x7FFFFFFF))
    note.title = (note.title and note.title ~= "") and note.title or "Untitled"
    note.map = note.map or "grid"
    note.items = note.items or {}
    note.t = (time and time()) or 0
    table.insert(list, 1, note)
    while #list > V.MAX_NOTES do table.remove(list) end
    return note
end

function V.Delete(id)
    local list = V.List()
    for i, n in ipairs(list) do
        if n.id == id then table.remove(list, i) return true end
    end
    return false
end

-- ------------------------------------------------------------------ send / receive
function ns.SendVisual(note, choice, target)
    local ok, count = ns.SendPayload("V", V.Pack(note), choice, target)
    if ok then ns.Print(string.format("Visual note \"%s\" sent (%d message%s).", note.title, count, count == 1 and "" or "s")) end
    return ok
end

ns.OnPayload.V = function(sender, channel, payload)
    local trusted, tier = ns.IsTrustedSender(sender, channel)
    if not trusted then
        if ns.WarnRejected then ns.WarnRejected(sender, "a visual note") end
        return
    end
    local data, skipped = V.Unpack(payload)
    if not data then return end
    local note = V.Add({ title = data.title, map = data.map, items = data.items, from = sender })
    note.unread = true
    ns.Print(string.format("Received visual note \"%s\" from %s. Open it with /yrt visual.", note.title, sender))
    if ns.OnVisualReceived then ns.OnVisualReceived(note, tier) end
end
