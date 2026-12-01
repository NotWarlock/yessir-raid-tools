-- JohnCena.lua: the "John Cena Level" addon, sideloaded into Yessir Raid Tools.
-- On level up it plays john.ogg and pulses john.tga over the whole screen. Credits: Media/CREDITS.txt.
-- Behaviour matches the original addon; the only difference is that it can be switched on and off.
local addonName, ns = ...

local MEDIA = "Interface\\AddOns\\" .. addonName .. "\\Media\\"
local frame

local function build()
    frame = CreateFrame("Frame", "YessirRaidToolsCena", UIParent)
    frame:SetFrameStrata("BACKGROUND")
    frame:SetClampedToScreen(true)
    frame:SetAllPoints(UIParent)
    local tex = frame:CreateTexture(nil, "BACKGROUND")
    tex:SetTexture(MEDIA .. "john.tga")
    tex:SetAlpha(0.4)
    tex:SetAllPoints(frame)
    frame:Hide()
    frame:SetScript("OnEvent", function(_, _, level) ns.CenaLevelUp(level) end)
end

-- The game has no per-sound volume. For anything below 100% the master volume is scaled down while the clip
-- plays (the clip itself stays on the Master channel, which always works) and put back when it ends.
-- Other game sounds are quieter for those few seconds too.
local savedMaster, restoreToken = nil, 0
local function playSound()
    if not PlaySoundFile then return end
    local c = ns.CenaConfig and ns.CenaConfig()
    local vol = tonumber(c and c.volume) or 100
    local master = (vol < 100 and type(GetCVar) == "function" and type(SetCVar) == "function") and tonumber(GetCVar("Sound_MasterVolume")) or nil
    if not master and savedMaster == nil then
        PlaySoundFile(MEDIA .. "john.ogg", ns.SoundChannel())
        return
    end
    if savedMaster == nil then savedMaster = master end          -- remember the real volume once, even if plays overlap
    SetCVar("Sound_MasterVolume", tostring(math.floor(savedMaster * math.max(0, vol) + 0.5) / 100))
    PlaySoundFile(MEDIA .. "john.ogg", ns.SoundChannel())
    restoreToken = restoreToken + 1
    local mine = restoreToken
    local function restore()
        if mine == restoreToken and savedMaster ~= nil then
            SetCVar("Sound_MasterVolume", tostring(savedMaster))
            savedMaster = nil
        end
    end
    if C_Timer and C_Timer.After then C_Timer.After(7, restore) else restore() end
end

function ns.CenaPlay()
    if not frame then build() end
    playSound()
    if UIFrameFlash then
        UIFrameFlash(frame, 0.5, 0.5, 6, false)
    else
        frame:Show()
        if C_Timer and C_Timer.After then C_Timer.After(6, function() frame:Hide() end) end
    end
end

-- Your own level-up: celebrate, then switch the addon off for good once you reach max level (if enabled).
function ns.CenaLevelUp(level)
    ns.CenaPlay()
    if ns.CenaQueueDelay then ns.CenaQueueDelay() end   -- keep queued guild celebrations from overlapping this one
    local c = ns.CenaConfig and ns.CenaConfig()
    if not (c and c.stopAtMax) then return end
    local lv = tonumber(level)
    if not lv and UnitLevel then lv = UnitLevel("player") end
    if lv and lv >= (c.maxLevel or 60) then
        -- turn off without cutting the celebration short: just stop listening and clear the saved switch
        if ns.db then ns.db.sideload = ns.db.sideload or {} ns.db.sideload.johncena = false end
        if frame then frame:UnregisterEvent("PLAYER_LEVEL_UP") end
        if ns.CenaQueueClear then ns.CenaQueueClear() end
        if ns.CenaGuildApply then ns.CenaGuildApply() end
        ns.Print(string.format("John Cena Level switched itself off: you reached level %d. Turn it back on from the Addons page.", lv))
        if ns.RefreshAddons then ns.RefreshAddons() end
    end
end

-- ------------------------------------------------------------------ guild level-ups
-- Optional: watch the guild roster and celebrate when a member's level goes up. Spam is limited three ways:
-- a queue that plays one celebration at a time with a minimum wait between them, and a maximum number per
-- hour. Several level-ups close together share one popup. It plays in combat too.
local DEFAULTS = { guild = false, popup = false, effect = false, cooldown = 10, maxHour = 30, popupY = 30, popupSecs = 6,
    stopAtMax = false, maxLevel = 60, volume = 50 }

local function cfg()
    local db = ns.db or {}
    db.cena = db.cena or {}
    for k, v in pairs(DEFAULTS) do
        if db.cena[k] == nil then db.cena[k] = v end
    end
    if (db.cena.v or 0) < 2 then                          -- v2: celebrations queue, so the old defaults were relaxed
        if db.cena.cooldown == 60 then db.cena.cooldown = 10 end
        if db.cena.maxHour == 10 then db.cena.maxHour = 30 end
        db.cena.v = 2
    end
    if (db.cena.v or 0) < 3 then db.cena.guild = false db.cena.v = 3 end   -- v3: guild level-up watching is off for everyone once; switch it on from the Addons page
    return db.cena
end
ns.CenaConfig = cfg

local function clock() return (GetTime and GetTime()) or 0 end

local function safe(v)
    if type(issecretvalue) == "function" and issecretvalue(v) then return nil end
    return v
end

-- Celebration queue. Every guild level-up adds one celebration; they play one after another, each starting
-- at least `cooldown` seconds after the previous one (never sooner than the sound lasts, so they never overlap).
-- A per-hour cap limits how many guild celebrations can play; the rest are dropped. Your own level-up plays at once.
local CELEBRATION = 6.5            -- seconds the sound and flash last
local MAX_QUEUE = 30
local queue, plays = {}, {}
local busyUntil, waiting = 0, false

local function gap() return math.max(cfg().cooldown or 10, CELEBRATION) end

local function underHourCap(t)
    local kept = {}
    for _, when in ipairs(plays) do
        if t - when < 3600 then kept[#kept + 1] = when end
    end
    plays = kept
    return #plays < (cfg().maxHour or 30)
end

local pump
pump = function()
    waiting = false
    if #queue == 0 then return end
    local t = clock()
    if t < busyUntil then
        waiting = true
        if C_Timer and C_Timer.After then C_Timer.After(busyUntil - t + 0.05, pump) end
        return
    end
    local item = table.remove(queue, 1)
    if not underHourCap(t) then
        queue = {}                                  -- hourly cap reached: drop what is waiting
        return
    end
    plays[#plays + 1] = t
    ns.CenaPlay()
    busyUntil = t + gap()
    if #queue > 0 then
        waiting = true
        if C_Timer and C_Timer.After then C_Timer.After(gap() + 0.05, pump) end
    end
end

function ns.CenaQueueCount() return #queue end

function ns.CenaQueueClear()
    queue = {}
end

local function enqueue(count)
    for _ = 1, count do
        if #queue >= MAX_QUEUE then break end
        queue[#queue + 1] = true
    end
    if not waiting then pump() end
end

-- popup toast, centred at the top of the screen
local toast, toastLines, toastGen = nil, {}, 0
local MAX_LINES = 4

local function classHex(class)
    local c = RAID_CLASS_COLORS and class and RAID_CLASS_COLORS[class]
    if not c then return "ffd100" end
    return string.format("%02x%02x%02x", math.floor(c.r * 255 + 0.5), math.floor(c.g * 255 + 0.5), math.floor(c.b * 255 + 0.5))
end

local function placeToast()
    toast:ClearAllPoints()
    toast:SetPoint("TOP", UIParent, "TOP", 0, -(cfg().popupY or 30))
end

local function buildToast()
    local W = ns.W
    local C = W.C
    toast = W.Box(UIParent, { 0.076, 0.057, 0.046, 0.94 }, C.border, "YessirRaidToolsToast")
    toast:SetSize(340, 60)
    toast:SetFrameStrata("FULLSCREEN_DIALOG")
    toast:EnableMouse(false)
    local bar = toast:CreateTexture(nil, "OVERLAY")
    bar:SetPoint("TOPLEFT", 1, -1)
    bar:SetPoint("TOPRIGHT", -1, -1)
    bar:SetHeight(2)
    W.OnAccent(function() local r, g, b = W.Accent() bar:SetColorTexture(r, g, b, 1) end)
    toast.head = W.Text(toast, 10, C.dim)
    toast.head:SetPoint("TOPLEFT", 12, -9)
    toast.head:SetText("GUILD LEVEL UP")
    toast.body = W.Text(toast, 14, C.text)
    toast.body:SetPoint("TOPLEFT", 12, -26)
    toast.body:SetWidth(316)
    toast.body:SetJustifyV("TOP")
    toast:Hide()
    placeToast()
end

-- entries: { { name, level, class } ... }. Added to what is already showing, then the timer restarts.
function ns.CenaToast(entries)
    if not (ns.W and entries and #entries > 0) then return end
    if not toast then buildToast() end
    for _, e in ipairs(entries) do
        toastLines[#toastLines + 1] = string.format("|cff%s%s|r reached level |cff40d973%d|r", classHex(e.class), e.name, e.level)
    end
    while #toastLines > 12 do table.remove(toastLines, 1) end
    local shown = {}
    local first = math.max(1, #toastLines - MAX_LINES + 1)
    for i = first, #toastLines do shown[#shown + 1] = toastLines[i] end
    if first > 1 then table.insert(shown, 1, string.format("|cff8c919c+%d earlier|r", first - 1)) end
    toast.body:SetText(table.concat(shown, "\n"))
    toast:SetHeight(38 + 18 * #shown)
    placeToast()
    toast:Show()
    toastGen = toastGen + 1
    local mine = toastGen
    if C_Timer and C_Timer.After then
        C_Timer.After(cfg().popupSecs or 6, function()
            if mine == toastGen then toast:Hide() toastLines = {} end
        end)
    end
end

function ns.CenaPlaceToast() if toast then placeToast() end end

function ns.CenaQueueDelay()
    busyUntil = math.max(busyUntil, clock() + gap())
end

-- Called with the level-ups found in one roster scan.
function ns.CenaGuildLevelUps(ups)
    local c = cfg()
    if c.popup then ns.CenaToast(ups) end
    if c.effect then enqueue(#ups) end
end

-- roster watching
local watch, ticker, levels, lastScan = nil, nil, nil, -100
local SCAN_GAP, POLL = 5, 30

local function selfName()
    return UnitName and UnitName("player") or nil
end

local function scan()
    local t = clock()
    if t - lastScan < SCAN_GAP then return end
    lastScan = t
    if not (GetNumGuildMembers and GetGuildRosterInfo) then return end
    local okN, n = pcall(GetNumGuildMembers)
    n = okN and safe(n) or 0
    if type(n) ~= "number" or n < 1 then return end
    local fresh, ups = {}, {}
    if levels then for name, lv in pairs(levels) do fresh[name] = lv end end   -- keep people not listed this time
    local me = selfName()
    for i = 1, n do
        local ok, name, _, _, level, _, _, _, _, _, _, class = pcall(GetGuildRosterInfo, i)
        name, level, class = safe(name), safe(level), safe(class)
        if ok and type(name) == "string" and type(level) == "number" and level > 0 then
            local base = (ns.BaseName and ns.BaseName(name)) or string.match(name, "^[^-]+") or name
            if levels and levels[name] and level > levels[name] and base ~= me then
                ups[#ups + 1] = { name = base, level = level, class = class }
            end
            fresh[name] = level
        end
    end
    local first = (levels == nil)
    levels = fresh
    if first then return end                       -- the first scan only records who is at what level
    if #ups > 0 then
        table.sort(ups, function(a, b) return a.level > b.level end)
        ns.CenaGuildLevelUps(ups)
    end
end
ns.CenaScan = scan

local function request()
    local req = (C_GuildInfo and C_GuildInfo.GuildRoster) or GuildRoster
    if req then pcall(req) end
end

local function wantsGuild()
    return ns.Sideload and ns.Sideload.IsOn("johncena") and cfg().guild and true or false
end

local function stopTicker()
    if ticker then ticker:Cancel() ticker = nil end
end

-- Start or stop watching, depending on the switches and on whether you are in a guild.
function ns.CenaGuildApply()
    if wantsGuild() then
        if not watch then
            watch = CreateFrame("Frame")
            watch:SetScript("OnEvent", function(_, event)
                if event == "GUILD_ROSTER_UPDATE" then scan() else ns.CenaGuildApply() end
            end)
        end
        watch:RegisterEvent("PLAYER_GUILD_UPDATE")          -- joining or leaving a guild re-checks
        watch:RegisterEvent("PLAYER_ENTERING_WORLD")        -- guild info is not ready at the very first load
        if IsInGuild and IsInGuild() then
            watch:RegisterEvent("GUILD_ROSTER_UPDATE")
            if not ticker and C_Timer and C_Timer.NewTicker then ticker = C_Timer.NewTicker(POLL, request) end
            request()
        else
            watch:UnregisterEvent("GUILD_ROSTER_UPDATE")
            stopTicker()
            levels = nil
        end
    else
        if watch then
            watch:UnregisterEvent("GUILD_ROSTER_UPDATE")
            watch:UnregisterEvent("PLAYER_GUILD_UPDATE")
            watch:UnregisterEvent("PLAYER_ENTERING_WORLD")
        end
        stopTicker()
        levels = nil                                -- next time we start from a fresh baseline
    end
end

-- ------------------------------------------------------------------ options window
local options
function ns.CenaOptions()
    local W = ns.W
    local C = W.C
    if not options then
        options = W.Modal("YessirRaidToolsCenaOptions", 520, 592)
        options.title:SetText("John Cena Level options")
        local inner = 488
        options.rows = {}
        local y = -44
        local function toggle(key, label, desc, after)
            local row = W.Toggle(options, label, desc, inner,
                function() return cfg()[key] end,
                function(v) cfg()[key] = v and true or false if after then after(v) end end)
            row:SetPoint("TOPLEFT", 16, y)
            y = y - 44
            options.rows[#options.rows + 1] = row
        end
        local function slider(key, label, lo, hi, step, fmt, after)
            local row = W.Slider(options, label, inner, lo, hi, step,
                function() return cfg()[key] end,
                function(v) cfg()[key] = v if after then after(v) end end, fmt)
            row:SetPoint("TOPLEFT", 16, y)
            y = y - 46
            options.rows[#options.rows + 1] = row
        end
        toggle("guild", "Celebrate guild level-ups", "Checks the guild roster about every 30 seconds. The first check only records levels.", function() ns.CenaGuildApply() end)
        toggle("stopAtMax", "Switch off when I reach level 60", "After your own level 60 celebration the addon turns itself off. Turn it on again from the Addons page.")
        toggle("popup", "Show a popup", "Who levelled up and what level they reached, near the top of the screen.")
        toggle("effect", "Play the sound and flash", "Off = popup only. Each level-up queues one celebration; they play back to back.")
        slider("cooldown", "Wait at least this long between celebrations", 5, 600, 5, function(v) return string.format("%d s", v) end)
        slider("maxHour", "Most celebrations per hour", 1, 300, 1, function(v) return string.format("%d", v) end)
        slider("volume", "Sound volume", 0, 100, 5, function(v) return string.format("%d%%", v) end)
        slider("popupY", "Popup distance from the top of the screen", 0, 400, 5, function(v) return string.format("-%d", v) end, function() ns.CenaPlaceToast() end)
        slider("popupSecs", "Popup stays for", 2, 20, 1, function(v) return string.format("%d s", v) end)
        options.testToast = W.Button(options, "Test popup", 110, function()
            ns.CenaToast({ { name = "Thrall", level = 60, class = "SHAMAN" } })
        end)
        options.testToast:SetPoint("BOTTOMLEFT", 16, 14)
        options.close = W.Button(options, "Close", 90, function() options:Hide() end, true)
        options.close:SetPoint("BOTTOMRIGHT", -16, 14)
    end
    for _, row in ipairs(options.rows) do row:Refresh() end
    options:Show()
end

local function apply(on)
    if on then
        if not frame then build() end
        frame:RegisterEvent("PLAYER_LEVEL_UP")
    elseif frame then
        frame:UnregisterEvent("PLAYER_LEVEL_UP")
        if UIFrameFlashStop then pcall(UIFrameFlashStop, frame) end
        frame:Hide()
    end
    if not on then ns.CenaQueueClear() end
    ns.CenaGuildApply()
end

ns.Sideload.Register({
    key = "johncena",
    name = "John Cena Level",
    notes = "Plays the John Cena theme and pulses his picture across the screen when you level up. Options: also for guild members.",
    credit = "From the John Cena addon by Mark, Geoff and John Cena! (CurseForge: John Cena Level)",
    default = true,
    apply = apply,
    test = function() ns.CenaPlay() end,
    options = function() ns.CenaOptions() end,
})
